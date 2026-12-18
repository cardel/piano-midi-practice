#!/usr/bin/env python3
"""Inspecciona un Standard MIDI File y reporta lo que condiciona el MVP.

Sin dependencias: parser propio sobre biblioteca estandar. Es tambien la
implementacion de referencia contra la que se contrasta el parser en Dart.

    ./inspeccionar_midi.py ../app/assets/canciones/himno-a-la-alegria.mid
"""

import collections
import struct
import sys

NOMBRES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def nombre(altura):
    """60 -> C4, siguiendo la convencion de MIDI donde C4 es el do central."""
    return f"{NOMBRES[altura % 12]}{altura // 12 - 1}"


def _vlq(datos, i):
    """Lee una cantidad de longitud variable; devuelve (valor, indice nuevo)."""
    valor = 0
    while True:
        byte = datos[i]
        i += 1
        valor = (valor << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return valor, i


def leer(ruta):
    """Devuelve (cabecera, notas). Cada nota es un dict con tiempo en ticks."""
    datos = open(ruta, "rb").read()
    if datos[:4] != b"MThd":
        raise ValueError(f"{ruta} no empieza con MThd")

    largo_cab, formato, n_pistas, division = struct.unpack(">IHHH", datos[4:14])
    if division & 0x8000:
        raise ValueError("division SMPTE no soportada; se espera PPQ")

    i = 8 + largo_cab
    tempos, compases, notas, pistas = [], [], [], []

    for indice in range(n_pistas):
        if datos[i:i + 4] != b"MTrk":
            raise ValueError(f"pista {indice} no empieza con MTrk")
        largo = struct.unpack(">I", datos[i + 4:i + 8])[0]
        cuerpo = datos[i + 8:i + 8 + largo]
        i += 8 + largo

        j, tick, estado = 0, 0, None
        abiertas = collections.defaultdict(list)
        titulo = ""
        while j < len(cuerpo):
            delta, j = _vlq(cuerpo, j)
            tick += delta
            byte = cuerpo[j]
            if byte & 0x80:          # estado explicito
                estado = byte
                j += 1
            else:                    # running status: se reusa el anterior
                byte = estado

            if byte == 0xFF:
                meta = cuerpo[j]
                j += 1
                largo_meta, j = _vlq(cuerpo, j)
                carga = cuerpo[j:j + largo_meta]
                j += largo_meta
                if meta == 0x51:
                    tempos.append((tick, struct.unpack(">I", b"\0" + carga)[0]))
                elif meta == 0x58:
                    compases.append((tick, carga[0], 2 ** carga[1]))
                elif meta == 0x03:
                    titulo = carga.decode("latin-1")
            elif byte in (0xF0, 0xF7):
                largo_sysex, j = _vlq(cuerpo, j)
                j += largo_sysex
            else:
                evento, canal = byte & 0xF0, byte & 0x0F
                if evento in (0xC0, 0xD0):
                    j += 1
                    continue
                altura, velocidad = cuerpo[j], cuerpo[j + 1]
                j += 2
                # NOTE_ON con velocidad 0 equivale a NOTE_OFF
                if evento == 0x90 and velocidad > 0:
                    abiertas[(canal, altura)].append((tick, velocidad))
                elif evento == 0x80 or (evento == 0x90 and velocidad == 0):
                    if abiertas[(canal, altura)]:
                        inicio, vel = abiertas[(canal, altura)].pop(0)
                        notas.append({
                            "inicio": inicio, "duracion": tick - inicio,
                            "altura": altura, "velocidad": vel,
                            "canal": canal, "pista": indice,
                        })
        pistas.append(titulo)

    # Una nota que abre y cierra en el mismo tick no suena ni se puede
    # dibujar. Se descarta aqui para que este modulo y el parser en Dart
    # cuenten lo mismo; el total descartado se reporta en la cabecera.
    descartadas = sum(1 for n in notas if n["duracion"] == 0)
    notas = [n for n in notas if n["duracion"] > 0]
    notas.sort(key=lambda n: (n["inicio"], n["altura"]))
    cabecera = {"formato": formato, "division": division, "pistas": pistas,
                "tempos": tempos or [(0, 500000)], "compases": compases,
                "descartadas": descartadas}
    return cabecera, notas


def a_segundos(tick, cabecera):
    """Convierte ticks a segundos respetando los cambios de tempo."""
    microseg, previo, acumulado = cabecera["tempos"][0][1], 0, 0.0
    for tick_cambio, nuevo in cabecera["tempos"]:
        if tick_cambio >= tick:
            break
        acumulado += (tick_cambio - previo) * microseg / cabecera["division"] / 1e6
        previo, microseg = tick_cambio, nuevo
    return acumulado + (tick - previo) * microseg / cabecera["division"] / 1e6


FRACCION_SIMULTANEIDAD = 12  # un doceavo de negra, la fusa de tresillo


def agrupar(notas, cabecera, fraccion=FRACCION_SIMULTANEIDAD):
    """Agrupa en acordes las notas que arrancan dentro de la misma ventana.

    La ventana es un doceavo de negra contado desde la primera nota del grupo,
    en ticks, asi que sigue al tempo. Replica `Cancion.agrupar`, que mide lo
    mismo en milisegundos al tempo de la primera nota.
    """
    grupos, actual = [], [notas[0]]
    for nota in notas[1:]:
        if (nota["inicio"] - actual[0]["inicio"]) * fraccion < cabecera["division"]:
            actual.append(nota)
        else:
            grupos.append(actual)
            actual = [nota]
    grupos.append(actual)
    return grupos


def _manos_por_voz(notas, voz):
    """Con dos o mas voces, la mas aguda es la derecha y la mas grave la
    izquierda; cada voz intermedia va a la mano cuya media le queda mas cerca."""
    alturas = collections.defaultdict(list)
    for n in notas:
        alturas[n[voz]].append(n["altura"])
    medias = {v: sum(a) / len(a) for v, a in alturas.items()}
    if len(medias) < 2 or len(set(medias.values())) < 2:
        return None
    aguda, grave = max(medias.values()), min(medias.values())
    mano_de = {v: "derecha" if aguda - m < m - grave else "izquierda"
               for v, m in medias.items()}
    return [mano_de[n[voz]] for n in notas]


def manos(notas, cabecera, corte=60):
    """Reparte las notas entre las dos manos; devuelve una lista paralela.

    Solo cuentan las pistas con notas, de modo que una pista de director no
    es una mano. Con varias, la de altura media mayor es la derecha. Con una
    sola pista y varios canales, deciden los canales con la misma regla. Si no,
    se decide por grupo: si cabe en una octava va entero a una mano segun su
    centro frente a C4; si no, se corta por el mayor salto entre alturas.

    Replica `Cancion.conManos` del parser en Dart; las dos implementaciones
    tienen que coincidir para que la de Python siga sirviendo de referencia.
    """
    por_pista = _manos_por_voz(notas, "pista")
    if por_pista:
        return por_pista
    if len({n["pista"] for n in notas}) == 1:
        por_canal = _manos_por_voz(notas, "canal")
        if por_canal:
            return por_canal
    asignadas = {}
    for grupo in agrupar(notas, cabecera):
        orden = sorted(grupo, key=lambda n: n["altura"])
        grave, aguda = orden[0]["altura"], orden[-1]["altura"]
        if aguda - grave <= 12:
            mano = "derecha" if grave + aguda >= 2 * corte else "izquierda"
            for n in orden:
                asignadas[id(n)] = mano
            continue
        corte_en = max(range(1, len(orden)), key=lambda i: (
            orden[i]["altura"] - orden[i - 1]["altura"],
            -abs(orden[i]["altura"] + orden[i - 1]["altura"] - 2 * corte),
            -i))
        for i, n in enumerate(orden):
            asignadas[id(n)] = "derecha" if i >= corte_en else "izquierda"
    return [asignadas[id(n)] for n in notas]


def main():
    if len(sys.argv) != 2:
        sys.exit(f"uso: {sys.argv[0]} <archivo.mid>")
    cabecera, notas = leer(sys.argv[1])

    print(f"formato={cabecera['formato']}  pistas={len(cabecera['pistas'])}  "
          f"PPQ={cabecera['division']}")
    for indice, titulo in enumerate(cabecera["pistas"]):
        de_pista = [n for n in notas if n["pista"] == indice]
        if not de_pista:
            print(f"  pista {indice}: sin notas  '{titulo}'")
            continue
        alturas = [n["altura"] for n in de_pista]
        canales = sorted({n["canal"] for n in de_pista})
        print(f"  pista {indice}: notas={len(de_pista):4d}  canales={canales}  "
              f"ambito={nombre(min(alturas))}..{nombre(max(alturas))}  '{titulo}'")

    bpms = [(t, round(60_000_000 / us, 2)) for t, us in cabecera["tempos"]]
    print(f"\ntempo: {bpms}")
    print(f"compas: {cabecera['compases'] or 'sin meta'}")

    if cabecera["descartadas"]:
        print(f"\ndescartadas {cabecera['descartadas']} notas de duracion cero")

    fin = max(n["inicio"] + n["duracion"] for n in notas)
    alturas = [n["altura"] for n in notas]
    print(f"notas={len(notas)}  duracion={a_segundos(fin, cabecera):.1f}s  "
          f"ambito={nombre(min(alturas))}..{nombre(max(alturas))} "
          f"({max(alturas) - min(alturas)} semitonos)")

    reparto = collections.Counter(manos(notas, cabecera))
    print(f"manos: derecha={reparto['derecha']}  izquierda={reparto['izquierda']}")

    grupos = agrupar(notas, cabecera)
    tamanos = collections.Counter(len(g) for g in grupos)
    solas = tamanos.get(1, 0)
    print(f"grupos={len(grupos)}  tamanos={dict(sorted(tamanos.items()))}")
    print(f"monofonicos={solas} ({solas / len(grupos):.0%})  "
          f"acordes={len(grupos) - solas} ({1 - solas / len(grupos):.0%})")


if __name__ == "__main__":
    main()
