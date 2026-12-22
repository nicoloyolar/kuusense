# Funda del EmotiBit (preliminar)

Funda blanda de **una sola pieza**, pensada para filamento flexible (TPU 95A). El equipo entra por la abertura superior estirando el borde, como una funda de celular. La base ovalada se ensancha hacia la piel para repartir la presión y lleva dos ranuras para una correa con velcro de 20 mm.

## Archivos
- `out/case.stl`: la pieza para imprimir.
- `out/top.png`, `out/side.png`, `out/bottom.png`: vistas previas.

## Impresión sugerida
- TPU 95A (o similar), boquilla de 0,4 mm, capa de 0,2 mm, velocidad baja (20–30 mm/s).
- Con el lado de la piel (la base ovalada) sobre la cama, **sin soportes**. El borde superior sobresale 3 mm hacia adentro; en TPU se imprime bien sin soporte.
- Relleno 15–20 %, 3 perímetros.

## Medidas
- Espacio interior para el equipo: 62 × 25 × 23 mm, con 0,2 mm por lado (el TPU sujeta el equipo al estirarse).
- Cuerpo: unos 66 × 29 × 27 mm. Base ovalada: 70 × 50 mm.
- Ventana en la base (44 × 16 mm) para que los sensores toquen la piel, con borde suavizado.
- Abertura para el cargador USB en un extremo (posición provisoria).
- Símbolo del logo en relieve en un costado y "KúuSense" en el otro.

## Ajustes
Todas las medidas están al inicio de `case.scad`. Después de cambiarlas, correr `make case` para regenerar el STL y las vistas.

`logo_symbol.scad` se generó con `trace_logo.py` (Python con pillow y scikit-image) a partir de `shared/kuusense_ui/assets/brand/logo.png`.
