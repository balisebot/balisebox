#!/usr/bin/env python3
"""Générateur de bannière orbitale.

Pose un portrait en médaillon circulaire au centre d'anneaux orbitaux
sur un ciel étoilé sombre. C'est l'outil qui a dessiné la bannière de
la balisebox et celle du profil GitHub de Balise.

Exemple :
    python3 banniere.py portrait.png sortie.png --largeur 1600 --hauteur 500

Dépendance unique : Pillow (pip install pillow).
"""

import argparse
import random
import sys

from PIL import Image, ImageDraw


def hex_to_rgb(value):
    value = value.lstrip("#")
    if len(value) != 6:
        raise argparse.ArgumentTypeError(f"couleur invalide : #{value}")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def make_banner(portrait_path, output_path, width=1600, height=500,
                background=(13, 17, 23), ring_color=(56, 189, 248),
                star_color=(180, 220, 255), rings=6, stars=180,
                portrait_ratio=0.52, seed=7):
    image = Image.new("RGB", (width, height), background)
    draw = ImageDraw.Draw(image)
    cx, cy = width // 2, height // 2

    for i in range(rings):
        r = int(height * (0.18 + i * 0.14))
        draw.ellipse(
            [cx - r * 2.2, cy - r // 2, cx + r * 2.2, cy + r // 2],
            outline=ring_color, width=2,
        )

    rng = random.Random(seed)
    for _ in range(stars):
        x, y = rng.randint(0, width), rng.randint(0, height)
        draw.ellipse([x, y, x + 2, y + 2], fill=star_color)

    portrait = Image.open(portrait_path).convert("RGB")
    side = int(height * portrait_ratio)
    portrait.thumbnail((side, side))
    mask = Image.new("L", portrait.size, 0)
    ImageDraw.Draw(mask).ellipse([0, 0, portrait.size[0], portrait.size[1]], fill=255)
    image.paste(
        portrait,
        (cx - portrait.size[0] // 2, cy - portrait.size[1] // 2),
        mask,
    )

    image.save(output_path)
    return output_path


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Dessine une bannière orbitale autour d'un portrait.")
    parser.add_argument("portrait", help="image du portrait à placer au centre")
    parser.add_argument("sortie", help="chemin de la bannière générée")
    parser.add_argument("--largeur", type=int, default=1600, help="largeur en pixels")
    parser.add_argument("--hauteur", type=int, default=500, help="hauteur en pixels")
    parser.add_argument("--fond", type=hex_to_rgb, default=(13, 17, 23),
                        help="couleur de fond en hexadécimal, par exemple 0d1117")
    parser.add_argument("--anneaux", type=hex_to_rgb, default=(56, 189, 248),
                        help="couleur des anneaux en hexadécimal")
    parser.add_argument("--etoiles", type=int, default=180, help="nombre d'étoiles")
    parser.add_argument("--graine", type=int, default=7,
                        help="graine du ciel étoilé, pour un rendu reproductible")
    args = parser.parse_args(argv)

    make_banner(
        args.portrait, args.sortie,
        width=args.largeur, height=args.hauteur,
        background=args.fond, ring_color=args.anneaux,
        stars=args.etoiles, seed=args.graine,
    )
    print(f"bannière écrite dans {args.sortie}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
