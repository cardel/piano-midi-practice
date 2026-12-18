#!/usr/bin/env python3
"""Genera el MIDI y la partitura en MusicXML del Himno a la alegría.

Melodía de Beethoven (1824), de dominio público, en un arreglo sencillo a dos
manos. Los dos archivos salen de los mismos datos, así que no pueden diferir.

    ./generar_himno.py CARPETA_MIDI CARPETA_PARTITURA
"""

import struct
import sys
from pathlib import Path

PPQ = 480
BPM = 100
ESCALA = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
TIPOS = {1: ("eighth", 0), 2: ("quarter", 0), 3: ("quarter", 1),
         4: ("half", 0), 8: ("whole", 0)}

# Cada nota es ALTURA:CORCHEAS; un acorde une alturas con '+'.
FRASE = ["E4:2 E4:2 F4:2 G4:2", "G4:2 F4:2 E4:2 D4:2", "C4:2 C4:2 D4:2 E4:2"]
ABIERTA = ["E4:3 D4:1 D4:4"]
CERRADA = ["D4:3 C4:1 C4:4"]
PUENTE = ["D4:2 D4:2 E4:2 C4:2", "D4:2 E4:1 F4:1 E4:2 C4:2",
          "D4:2 E4:1 F4:1 E4:2 D4:2", "C4:2 D4:2 G3:4"]
DERECHA = FRASE + ABIERTA + FRASE + CERRADA + PUENTE + FRASE + CERRADA

DO, SOL = "C3+E3+G3", "B2+D3+G3"
BASE = [f"{DO}:8", f"{SOL}:8", f"{DO}:8"]
IZQUIERDA = (BASE + [f"{SOL}:8"] + BASE + [f"{SOL}:4 {DO}:4"]
             + [f"{SOL}:4 {DO}:4"] * 2 + [f"{SOL}:8", f"{DO}:4 B2+D3:4"]
             + BASE + [f"{SOL}:4 {DO}:4"])


def leer(compas):
    """Devuelve [(alturas, corcheas)] y comprueba que el compás cuadre."""
    notas = [(a.split("+"), int(d))
             for a, d in (n.split(":") for n in compas.split())]
    assert sum(d for _, d in notas) == 8, compas
    return notas


def numero(altura):
    return 12 * (int(altura[1]) + 1) + ESCALA[altura[0]]


def vlq(n):
    salida = [n & 0x7F]
    while n := n >> 7:
        salida.insert(0, n & 0x7F | 0x80)
    return bytes(salida)


def pista(nombre, compases, velocidad, inicio=b""):
    datos = b"\x00\xff\x03" + vlq(len(nombre)) + nombre.encode() + inicio
    for alturas, corcheas in (n for c in compases for n in leer(c)):
        teclas = [numero(a) for a in alturas]
        for t in teclas:
            datos += bytes([0, 0x90, t, velocidad])
        for i, t in enumerate(teclas):
            espera = corcheas * PPQ // 2 if i == 0 else 0
            datos += vlq(espera) + bytes([0x80, t, 0])
    datos += b"\x00\xff\x2f\x00"
    return b"MTrk" + struct.pack(">I", len(datos)) + datos


def midi():
    tempo = (b"\x00\xff\x51\x03" + (60_000_000 // BPM).to_bytes(3, "big")
             + b"\x00\xff\x58\x04\x04\x02\x18\x08")
    return (b"MThd" + struct.pack(">IHHH", 6, 1, 2, PPQ)
            + pista("Mano derecha", DERECHA, 80, tempo)
            + pista("Mano izquierda", IZQUIERDA, 60))


def xml_notas(compas, pentagrama):
    salida = []
    for alturas, corcheas in leer(compas):
        tipo, puntillo = TIPOS[corcheas]
        for i, a in enumerate(alturas):
            salida.append(
                "<note>" + ("<chord/>" if i else "")
                + f"<pitch><step>{a[0]}</step><octave>{a[1]}</octave></pitch>"
                f"<duration>{corcheas}</duration><voice>{pentagrama}</voice>"
                f"<type>{tipo}</type>" + "<dot/>" * puntillo
                + f"<staff>{pentagrama}</staff></note>")
    return "".join(salida)


def musicxml():
    compases = []
    for i, (der, izq) in enumerate(zip(DERECHA, IZQUIERDA, strict=True), 1):
        cabecera = final = ""
        if i == 1:
            cabecera = (
                "<attributes><divisions>2</divisions><key><fifths>0</fifths>"
                "</key><time><beats>4</beats><beat-type>4</beat-type></time>"
                "<staves>2</staves>"
                '<clef number="1"><sign>G</sign><line>2</line></clef>'
                '<clef number="2"><sign>F</sign><line>4</line></clef>'
                '</attributes><direction placement="above"><direction-type>'
                "<metronome><beat-unit>quarter</beat-unit>"
                f"<per-minute>{BPM}</per-minute></metronome></direction-type>"
                f'<staff>1</staff><sound tempo="{BPM}"/></direction>')
        elif i % 4 == 1:
            cabecera = '<print new-system="yes"/>'
        if i == len(DERECHA):
            final = ('<barline location="right"><bar-style>light-heavy'
                     "</bar-style></barline>")
        compases.append(
            f'<measure number="{i}">{cabecera}{xml_notas(der, 1)}'
            f"<backup><duration>8</duration></backup>{xml_notas(izq, 2)}"
            f"{final}</measure>")
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<score-partwise version="4.0"><work><work-title>Himno a la alegría'
        '</work-title></work><identification><creator type="composer">'
        "L. van Beethoven</creator></identification><part-list>"
        '<score-part id="P1"><part-name></part-name></score-part></part-list>'
        '<part id="P1">\n' + "\n".join(compases)
        + "\n</part></score-partwise>\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    Path(sys.argv[1], "himno-a-la-alegria.mid").write_bytes(midi())
    Path(sys.argv[2], "himno-a-la-alegria.musicxml").write_text(
        musicxml(), encoding="utf-8")
