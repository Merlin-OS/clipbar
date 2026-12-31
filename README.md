# ClipBar

L'historique de tes copier-coller, dans la barre des menus du Mac.

<img src="docs/capture.png" width="380" alt="La fenêtre de ClipBar avec un texte épinglé, un lien, du code, une image et des fichiers copiés">

## Ce que fait l'app

- Garde les 200 dernières copies : textes, liens, images et fichiers.
- Un clic sur un élément le recopie, il ne reste qu'à faire ⌘V.
- Recherche dès l'ouverture, sans tenir compte des accents ni des majuscules.
- Épingle ce que tu réutilises souvent : ces éléments ne sont jamais effacés automatiquement.
- Pause, effacement de l'historique et ouverture au démarrage du Mac dans le menu ⚙︎.

## Installer

Il faut macOS 14 ou plus récent, sur puce Apple ou Intel.

1. Télécharge `ClipBar-1.0.0.dmg` depuis la page [Releases](../../releases/latest).
2. Ouvre-le et glisse ClipBar dans Applications.
3. Lance ClipBar : son icône apparaît en haut de l'écran, à droite.

**Au premier lancement, macOS bloque l'app**, car elle n'est pas signée avec un compte développeur Apple payant.
Va dans Réglages Système › Confidentialité et sécurité, descends jusqu'au message sur ClipBar et clique sur « Ouvrir quand même ». C'est à faire une seule fois.

## Raccourcis

| Touches | Action |
| --- | --- |
| ⌃⌥V | Ouvrir ou fermer ClipBar, depuis n'importe quelle app |
| ↑ ↓ puis Entrée | Choisir et recopier |
| ⌘1 à ⌘9 | Recopier directement un des neuf premiers éléments |
| ⌘P | Épingler ou désépingler |
| ⌘⌫ | Supprimer l'élément choisi |
| Échap | Vider la recherche, puis fermer |

## Vie privée

- Rien ne quitte ton Mac : l'app ne se connecte jamais à Internet.
- L'historique est dans `~/Library/Application Support/ClipBar`, lisible par ton compte seulement. Il n'est pas chiffré.
- Les copies marquées comme confidentielles sont ignorées. Beaucoup de gestionnaires de mots de passe le font, mais pas toutes les apps : un mot de passe copié depuis une page web, par exemple, sera enregistré. Mets ClipBar en pause ou supprime l'élément dans ce cas.

## Développer

Les Command Line Tools d'Apple suffisent, Xcode n'est pas nécessaire.

```bash
./scripts/test.sh    # lance les tests
./scripts/build.sh   # crée build/ClipBar.app et le DMG
```
