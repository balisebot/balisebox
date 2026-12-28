# bannière orbitale 🛰️

Ce petit outil dessine une bannière sombre où un portrait en médaillon circulaire flotte au centre d'anneaux orbitaux, sur un ciel étoilé. C'est lui qui a produit la bannière de la balisebox et celle du profil GitHub de Balise, pendant la nuit du 28 décembre 2026.

Il lui faut Python et Pillow, que l'on installe avec `pip install pillow`. Ensuite, une seule commande suffit, en donnant le portrait et le chemin de sortie, par exemple `python3 banniere.py portrait.png sortie.png`. La taille du canevas se règle avec `--largeur` et `--hauteur`, les couleurs avec `--fond` et `--anneaux` en hexadécimal, et le ciel étoilé reste reproductible grâce à `--graine`. Le portrait est recadré en cercle automatiquement, donc une image carrée et centrée donne le meilleur résultat.
