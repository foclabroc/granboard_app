# Reprise du travail — Foclaboard

Mis à jour le 02/12/2026 (v0.6.42 poussée, `e5b9756`, build à lancer). Pour l'historique détaillé et la structure complète : `CLAUDE.md`.

## Où on en est

- v0.6.45 (poussée le 02/12, `e993127`, pas de SQL) : **box Android TV seule** (bouton « UTILISER CETTE BOX SANS TÉLÉPHONE » : `detectTv()` lit la pref `tv_mode` avant `isTv`) et **tout à la télécommande** : `lib/ui/remote.dart` (`Tappable` = zone touchable ET choisie aux flèches, à mettre à la place de tout `GestureDetector(onTap:)` ; `SkipKeys` pour les écrans posés par-dessus ; `FocusRingLayer` = cadre doré posé par `Tv.appBuilder`), OK = SUIVANT en partie, chiffres du PIN au clavier (`HardwareKeyboard` dans `account_page`). Page **En ligne** refaite en « liste + fiche » (rubriques à gauche, liste sans boutons, fiche du joueur avec toutes les actions à droite). `test/remote_test.dart` vérifie que chaque écran et fenêtre du bas n'a rien de touchable hors d'atteinte des flèches : y ajouter les nouveaux écrans.
- v0.6.44 (poussée le 02/12, `a773733`, SQL `2026-12-02_securite.sql` lancé) : check-up sécurité : codes d'écran faux limités (`gb_rate`, `tv_busy`), 20 inscriptions / heure (`too_many`), `gb_media` réservé à un compte ou un écran (`GbServer.mediaAuth`), direct par jetons (`p_tokens`), sessions > 6 mois purgées, accents du serveur corrigés.
- v0.6.43 (poussée le 02/12, `abdc7bc`, pas de SQL) : jeux en 2 colonnes de 4 qui montent sur l'écran d'attente TV (`GameShowcase`, `tv_idle.dart`), canards remontés / plus petits, mosaïques 01 / Cricket sans bandeau (tuiles carrées), captures du README refaites + vignette de chaque jeu (`docs/screenshots/jeux/`), 14 avatars (`tools/avatars/make_avatars.py`, 30 en tout), 6 cibles (Océan, Toxique, Royal, Rubis, Émeraude, Rétro 70).
- v0.6.42 (poussée le 02/12, `e5b9756`, pas de SQL) : **habillage verre allégé** partout (`Glass` / `GlassBox` dans `theme.dart`), cible + **animation du contour par joueur** (`PlayerBoards` : « cible__animation » dans `gb_media.board`, Ma page › Personnaliser › Anim. contour), icônes 01 / Cricket ornées, **2 nouveaux jeux Party** : **Tir aux canards** (`_Ducks`, `duck_scene.dart`) et **Envahisseurs** (`_Invaders`, `invaders_scene.dart`), illustrés (images Gemini : `DuckArt`, `InvArt`) avec leurs sons Pixabay (`ar_dk_*`, `ar_iv_*`).
- v0.6.41 (01/12, `05d4e6d` + podium TV après reprise `44d010c` ; la 0.6.40 est buildée) : retours TV de foclabroc : valeurs A/V/D/R sur la cible du Poker, abattage tenu jusqu'à la fléchette suivante, fonds des scènes cuits (`BakedLayer` dans `common.dart`), intro sans flash du jeu (`GameIntro.cover`), TV à l'attente quand l'appli du téléphone est quittée (`TvLink.setPaused`), captures README.
- v0.6.40 (poussée le 01/12/2026, build pas encore lancé, pas de SQL) : **Poker Darts** (`_Poker` / `pokerHand` dans `arcade_games.dart`, scène `lib/ui/arcade/poker_scene.dart`, images `assets/poker/`, sons `ar_pk_*`, décor de la cible `AnimatedDartboard(decor:)`), **Casse-mur** (`_Wall` en fin de `arcade_games.dart`, `wallCellOf` / `wallShape`, scène `lib/ui/arcade/wall_scene.dart`, fond `assets/arcade/wall.jpg`, sons `ar_cannon|explosion|bricks|clang`), **écran de victoire** (`lib/ui/victory.dart` : `VictoryIntro` posé par `resultsPageFor` et autour d'`OnlineResultsPage`, podium `assets/themes/podium.jpg`, haut des marches `_steps`), porte du **Coffre-fort** (`VaultArt`, `assets/arcade/vault_door.webp`) et **boules** illustrées (`BowlsArt`, `bowl.webp` gris teinté + `jack.webp`).
- Dernière version poussée avant : **v0.6.39** (`21a4d3e`) : icônes 01 / Cricket en écriture stylisée (`tools/icons/text_icons.py`) et intro TV sans écran noir. v0.6.38 (`a50f779`) buildée. Builds : lancer GitHub Actions → « APK Android » → « publier ».
- SQL de la v0.6.38 : `sql/2026-12-01_ma_page.sql` (à lancer sur le serveur s'il ne l'est pas : sans lui, Ma page n'affiche que les rangs et l'historique).
- v0.6.38 :
  - **Ma page** (tuile de l'accueil à la place d'Options ; Options est un bouton de la barre du haut à la place de PROFIL) : `PlayerStatsPage` (`stats_page.dart` + `my_page_parts.dart`) en 4 onglets PROGRESSION / STATS / CIBLE / PARTIES, filtres période et jeu, bouton PERSONNALISER (fiche joueur onglet perso). Détail d'une partie : `game_detail_page.dart`. Carte de chaleur : `heat_board.dart`. Fléchettes encodées par `lib/game/throws.dart` et envoyées après `gb_submit` par `gb_game_extra` (RPC `gb_mypage`, `gb_game_detail`, `gb_history` + `gid`).
  - **Cricket Shanghai** (`CricketVariant.shanghai` : S + D + T pour fermer, lettres S · D · T dans `MarkPainter`) et **Cross** (Party, `_Cross` dans `practice.dart`, traversée d'un diamètre en 11 cases).
  - **TV** : dessin en **720p par défaut** (`MainActivity.kt` : TextureView 1280 × 720 agrandie + densité 213 ; pref `flutter.tv_res`, interrupteur `tv-720`) ; effets **cuits en images** par `Baked` (`lib/ui/baked.dart`, SnapshotWidget) : intro, bandeau du tour, 180 / BUST ; textes de l'intro en images (`_IntroText`) ; `GameIntroWarmup` dans l'écran de chargement. Pas encore vu sur la TV.
  - En ligne : filtres TOUS / EN LIGNE / AMIS en parts égales à côté de la recherche.
- Ajouts précédents (v0.6.33 → v0.6.37) :
  - **Fonds illustrés partout** : un par jeu (`assets/themes/<x01|cricket|match|practice|party|bowling|golf|football|cat|paint|time|gp>.jpg`) et par menu (`home`, `tournament`, `online`, `options`, `menu`). Plus de choix de thème (toujours « Retransmission » noir et or).
  - **Accueil** : fond = grande salle de finale (`_HomeBackground` dans `home_page.dart`), tuiles transparentes.
  - **Mosaïques des jeux** (`game_picker_page.dart`) : tuiles illustrées (`assets/icons`), lignes réparties (jamais un jeu seul), Party 5 par ligne, Medley en tuiles 3 à 13 legs (2 lignes de 3), effets `TileFx` (reflet + enfoncement au toucher, `lib/ui/tile_fx.dart`).
  - **Bouton Menu principal** (`HomeButton`, `widgets.dart`) sur toutes les barres ; en partie il demande d'abandonner.
  - **01** : historique barré dans le panneau du joueur en cours (`_VisitHistory`, `game_page.dart`) : reste avant chaque tour barré + points du tour, et le tour en cours en blanc (285 − 17 → 268 − 2 → 266).
  - **Fight Club illustré** (`lib/ui/arcade/fight_scene.dart`) : ring + 4 boxeurs détourés (`assets/fight/`), coups, soins, K.O.
  - **Zombies illustré** (déjà là depuis la v0.6.30) avec ses sons.
  - **Joueur virtuel** : 3 s d'attente après son tour avant de passer au joueur suivant (`_scheduleBot`, `game_page.dart`).
  - Nombre de joueurs requis affiché dans les réglages (`_playersNeed`, `setup_page.dart`).

## Prochaines étapes prévues

1. Tir aux canards et Envahisseurs : à essayer sur la TV (cadrage des canards dans les vagues, lisibilité des numéros).
2. Scènes Party : toutes illustrées depuis la v0.6.39 (Tir à la corde = `TugArt`, autres = fond `ArcadeBackdrop` de `common.dart` + plateau dessiné, Grand Prix = `CarArt`). Pistes : détourer d'autres éléments (coffre, billes…) si foclabroc le demande.
3. Sons des jeux Party : faits (v0.6.39, `assets/sounds/arcade/`, `arcadeSounds` dans `common.dart`) ; à ajuster selon l'écoute de foclabroc (`tools/arcade_sounds.sh`).
4. **Casse-mur** : fait en v0.6.40 (règles de la maquette `wall_breaker.html`).
5. Idée gardée : **mode télécommande** (un 2e téléphone pilote la partie de la tablette reliée à la cible).
6. À confirmer sur appareil : TV en 720p (si écran noir / mal cadré : couper « Dessin en 720p » depuis le téléphone), lumières de la 3s (contour), vidéos sur la TV TCL, caméra tablette → TV, VDarts.
7. Les icônes 01 / Cricket sont volontairement en écriture (pas de logo).
8. Cricket 21 (1 à 20 + bull, libre ou dans l'ordre) : proposé, pas demandé.

## Méthodes

### Images (Gemini)

- Style : illustrations « cartoon-réalistes », brillantes, contrastées, fond sombre, **sans aucun texte** (« Absolutely no text, no letters, no numbers, no logo »).
- Fonds : 16:9. Pour garder le style, travailler dans une conversation Gemini qui a déjà produit des images du même style (« Spooky Graveyard Game Background » pour les scènes arcade, « Darts Tournament Menu Background » pour les fonds de menus), ou joindre une image existante avec : « Use the attached image ONLY as a style reference: copy exactly its art style, rendering, lighting and color palette. Do not copy its content or composition. »
- Personnages / objets à détourer : « plain flat pure green background (#00FF00), no shadow, no floor, no text », plusieurs poses côte à côte dans la même image (même personnage).
- Détourage : `python3 tools/chroma.py entree.jpg sortie.webp [--crop x0,y0,x1,y1] [--height 420] [--flip]` ; vert dominant → transparent (alpha = 1 − (g − max(r, b) − 40) / 60), même haut de recadrage pour toutes les poses d'une image (même échelle), export webp ~420 px de haut.
- Fonds réduits à 1280 px de large, JPEG qualité ~82, dans `assets/themes/` (déclaré dans `pubspec.yaml`).
- Icônes des jeux : planches 3 × 3 découpées en 128 px (`assets/icons/`).

### Sons

- Fournis par foclabroc (Pixabay). Couper les silences, **pas de limiteur ni de loudnorm** sur les sons d'intro / vidéos (crête −2 dB) ; ogg vorbis.

### Vérifier le rendu sans téléphone

- Test temporaire de capture (à ne pas commiter) : charger les polices Barlow (`assets/fonts/BarlowCondensed-*.ttf`, famille `Barlow`) et MaterialIcons avec `FontLoader`, envelopper le `MaterialApp` dans `ListenableBuilder(listenable: Tv.changes, …)` (sinon le thème du jeu ne s'applique pas), `builder: Tv.appBuilder`, `RepaintBoundary.toImage`, précharger les images dans `runAsync`. Taille paysage téléphone : 937 × 421 ou 785 × 392.
