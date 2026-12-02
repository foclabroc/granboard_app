# Foclaboard

**Foclaboard** est une appli Android (Flutter) de fléchettes pour les cibles électroniques **GranBoard** (Dash et 3s), connectées en Bluetooth, et aussi les **VDarts** (H2, H3, H4, MINI ; pas encore essayé sur une vraie VDarts). Elle se joue en paysage, téléphone ou tablette posé à côté de la cible. Les comptes, stats, rangs et classements sont sur le serveur maison. Le même APK sert aussi d'écran sur une Android TV ou une tablette (ou d'appli complète sur une box Android TV, à la télécommande), et permet de jouer en ligne, chacun chez soi.

![Accueil](docs/screenshots/accueil.jpg)

## Sommaire

- [Installation](#installation)
- [Démarrer](#démarrer)
- [Les jeux](#les-jeux)
- [Préparer une partie](#préparer-une-partie)
- [Pendant la partie](#pendant-la-partie)
- [Joueurs, stats et rangs](#joueurs-stats-et-rangs)
- [Jeu en ligne](#jeu-en-ligne)
- [Tournois](#tournois)
- [Écran TV](#écran-tv)
- [Personnalisation](#personnalisation)
- [Son et annonceur](#son-et-annonceur)
- [Options et outils](#options-et-outils)
- [Serveur](#serveur)
- [Build](#build)

## Installation

### Sur le téléphone ou la tablette

1. Télécharge la dernière version : **[Foclaboard.apk](https://github.com/foclabroc/granboard_app/releases/latest/download/Foclaboard.apk)** (ou la page [Releases](https://github.com/foclabroc/granboard_app/releases/latest)). Un joueur qui a déjà l'appli peut aussi te montrer le **QR code** (Options › Partager l'appli) ou te l'envoyer par **SMS**.
2. Ouvre le fichier téléchargé. La première fois, Android demande d'autoriser l'installation depuis le navigateur (ou le gestionnaire de fichiers) : accepte, puis **Installer**.
3. Ensuite, les mises à jour se font depuis l'appli : elle prévient au lancement quand une nouvelle version est sortie.

### Sur une Android TV / Google TV (avec LocalSend)

La TV n'a pas de navigateur pratique : le plus simple est d'envoyer l'APK depuis le téléphone avec **LocalSend** (gratuit, sur le Play Store du téléphone **et** de la TV).

1. **Sur la TV** : Play Store › cherche **LocalSend** › Installer, puis ouvre-le une fois (il affiche le nom de la TV).
2. **Sur la TV, autorise LocalSend à installer des applis** : Paramètres › Applis (ou Système) › Sécurité et restrictions › **Sources inconnues** › active **LocalSend**. Sur certaines Google TV, ce menu n'apparaît qu'après avoir activé le mode développeur : Paramètres › Système › À propos › appuie 7 fois sur **Build de l'OS Android TV**. Le chemin exact change un peu selon la marque de la TV.
3. **Sur le téléphone** : installe LocalSend aussi, et télécharge [Foclaboard.apk](https://github.com/foclabroc/granboard_app/releases/latest/download/Foclaboard.apk).
4. Téléphone et TV sur le **même Wi-Fi**, LocalSend ouvert des deux côtés. Sur le téléphone : **Envoyer** › **Fichier** › choisis `Foclaboard.apk` › touche la TV dans la liste.
5. **Sur la TV** : accepte la réception, puis ouvre le fichier reçu (dans LocalSend, l'historique ou le dossier Téléchargements) › **Installer**.
6. Lance **Foclaboard** depuis l'écran d'accueil de la TV : il démarre directement en **mode écran** et affiche un code à 4 caractères. Voir [Écran TV](#écran-tv) pour le relier au téléphone.

Pour une mise à jour de la TV, refais simplement les étapes 3 à 5 avec la nouvelle version : l'appli est remplacée, le code et les réglages sont gardés.

## Démarrer

1. Ferme l'appli GranBoard officielle : la cible n'accepte qu'une connexion Bluetooth à la fois.
2. **Premier lancement** : crée ton profil principal (pseudo + code à 4 chiffres), ou « J'ai déjà un compte », ou « Plus tard ».
3. Touche la pastille **cible** en haut de l'accueil, puis ta GranBoard. Ensuite l'appli s'y reconnecte toute seule.
4. Choisis une tuile, règle la partie, **LANCER**. Le bouton de la cible (ou « Suivant ») passe au joueur suivant.

L'accueil, en 8 tuiles : **01**, **Cricket**, **Party**, **Tournois**, **Medley**, **Entraînement**, **En ligne**, **Ma page**. La barre du haut donne accès aux joueurs du téléphone, aux **STATS** (classements), à la **TV**, au **CAST**, au **SON** et aux **OPTIONS**.

## Les jeux

Chaque jeu se règle dans son tableau de configuration (voir plus bas). Le bouton **RÈGLES** affiche les règles complètes selon les réglages choisis. Les règles relevées et les choix faits sont aussi dans `docs/regles_granboard.md`.

### 01 (X01)

![01](docs/screenshots/x01.jpg)

| 501 en partie | Freeze 501 (équipes) |
|---|---|
| <img src="docs/screenshots/jeux/x01_501.jpg" width="400"> | <img src="docs/screenshots/jeux/x01_freeze.jpg" width="400"> |

Partir de 301, 501, 701 ou 901 et descendre **exactement à 0**.

- **Début** : Open (tout compte), Double (il faut un double pour commencer) ou Master (double, triple ou bull).
- **Fin** : Open, Double ou Master. Dépasser, tomber à 1 en Double/Master ou finir sur une mauvaise fléchette = **bust** : retour au score du début de la manche.
- **Bull** : 25/50 ou 50/50 (le 25 vaut alors 50 et compte comme un double).
- **Manches** : sans limite ou limitées ; à la limite, le plus petit reste gagne.
- **Freeze (équipes)** : 2 équipes de même taille qui jouent en alternance. Une équipe dont le total restant dépasse celui de l'adversaire est **gelée** : elle ne peut pas finir. Le joueur qui finit fait gagner son équipe.
- **Fins conseillées** : la combinaison conseillée et 2 autres s'affichent dès qu'une fin est possible, avec la zone à viser sur la cible.

### Cricket

![Cricket](docs/screenshots/cricket.jpg)

Fermer les numéros (3 marques : simple = 1, double = 2, triple = 3) puis marquer des points dessus. 2 à 10 joueurs, en individuel ou en **équipes**, avec une limite de manches (20 par défaut).

| Variante | Règle | Aperçu |
|---|---|---|
| **Cricket** | 20 à 15 et bull. Un numéro fermé rapporte des points tant qu'un adversaire ne l'a pas fermé. Tout fermer avec le meilleur score pour gagner. | <img src="docs/screenshots/jeux/cr_standard.jpg" width="200"> |
| **Cut Throat** | Les points vont aux adversaires qui n'ont pas fermé le numéro : le plus petit score gagne. | <img src="docs/screenshots/jeux/cr_cutThroat.jpg" width="200"> |
| **Cricket caché** | 7 cibles tirées au hasard (1 à 20 et bull), cachées : touche un numéro pour le découvrir. | <img src="docs/screenshots/jeux/cr_hidden.jpg" width="200"> |
| **Cut Throat caché** | Cibles cachées + points donnés aux adversaires. | <img src="docs/screenshots/jeux/cr_hiddenCutThroat.jpg" width="200"> |
| **Wildcard** | 6 numéros tirés entre 7 et 20 (+ bull) ; tant que personne ne les a marqués, ils changent à chaque manche. | <img src="docs/screenshots/jeux/cr_wildcard.jpg" width="200"> |
| **No Score** | Pas de points : le premier qui ferme tout gagne. | <img src="docs/screenshots/jeux/cr_noScore.jpg" width="200"> |
| **Triple Only** | 20 à 15 sans bull, seuls les triples comptent (un triple ferme). | <img src="docs/screenshots/jeux/cr_tripleOnly.jpg" width="200"> |
| **Mickey Mouse** | 20 à 12, puis Doubles, Triples et bull. Un double ou un triple inutile marque sur « D » ou « T ». | <img src="docs/screenshots/jeux/cr_mickeyMouse.jpg" width="200"> |
| **Cricket Shanghai** | 20 à 15 et bull, mais pour fermer un numéro il faut son simple, son double et son triple (bull : 25 et 50). Les lettres S · D · T s'allument au fur et à mesure. | <img src="docs/screenshots/jeux/cr_shanghai.jpg" width="200"> |

Deux vues au choix (bouton VUE) : **classique** façon GranBoard (numéros au centre, joueurs de chaque côté) ou **en lignes** (un joueur par ligne, idéale à beaucoup).

### Medley

![Medley](docs/screenshots/medley.jpg)

<img src="docs/screenshots/jeux/match.jpg" width="400" alt="Medley en partie">

Un match en plusieurs **legs** : 3, 5, 7, 9, 11 ou 13 legs, le premier à la majorité gagne. Le jeu de chaque leg se choisit : 301, 501, 701, 901 ou Cricket. Le joueur qui commence tourne à chaque leg. Les règles du 01 (début, fin, bull) valent pour tous les legs de 01.

### Entraînement (18 jeux)

![Entraînement](docs/screenshots/entrainement.jpg)

À jouer seul ou à plusieurs. Le meilleur score de chaque jeu est gardé et classé.

| Jeu | Règle | Aperçu |
|---|---|---|
| **Count Up** | Chaque fléchette rapporte sa valeur : le plus gros total gagne. 33 manches = défi des 99 fléchettes. | <img src="docs/screenshots/jeux/pr_countUp.jpg" width="200"> |
| **Target 20** | Vise le 20 : simple = 1 touche, double = 2, triple = 3. Le premier à l'objectif gagne. | <img src="docs/screenshots/jeux/pr_target20.jpg" width="200"> |
| **Target Bull** | Vise le bull : 25 = 1 touche, 50 = 2. | <img src="docs/screenshots/jeux/pr_targetBull.jpg" width="200"> |
| **Choix de cible** | Choisis ta cible (et changes-en avant ta 1re fléchette) ; simple = 1, double = 2, triple = 3. | <img src="docs/screenshots/jeux/pr_targetChoice.jpg" width="200"> |
| **Target Hat** | Hat trick : tes 3 fléchettes de la manche dans la cible choisie. | <img src="docs/screenshots/jeux/pr_targetHat.jpg" width="200"> |
| **Target Horse** | White Horse : 3 triples sur 3 numéros différents du Cricket dans la même manche. | <img src="docs/screenshots/jeux/pr_targetHorse.jpg" width="200"> |
| **Half It** | Départ à 40. 9 manches (15, 16, doubles, 17, 18, triples, 19, 20, bull) ; aucune touche = score divisé par 2. | <img src="docs/screenshots/jeux/pr_halfIt.jpg" width="200"> |
| **Delta Shoot** | Comme Half It sur 16 manches, jusqu'au double bull. | <img src="docs/screenshots/jeux/pr_deltaShoot.jpg" width="200"> |
| **Rotation** | Le 1, puis le 2… jusqu'au 20, puis 3 bulls. Option doubles ou triples seulement. | <img src="docs/screenshots/jeux/pr_rotation.jpg" width="200"> |
| **Shoot Force** | 1 à 20 puis bull : chaque touche vaut sa valeur × ta série. 3 triples = +3 000, bull 10 000, double bull 100 000. | <img src="docs/screenshots/jeux/pr_shootForce.jpg" width="200"> |
| **Oniren** | Une cible au hasard par manche : 2 simples + 1 double ou triple dessus. Manche ratée = une vie en moins (3 vies). | <img src="docs/screenshots/jeux/pr_oniren.jpg" width="200"> |
| **CR Count Up** | 20, 19… 15, bull, puis au choix : points = valeur × marques. | <img src="docs/screenshots/jeux/pr_crCountUp.jpg" width="200"> |
| **CR Multiple** | 20 à 15 puis bull, fléchettes ×1, ×2, ×3, manches bonus ; rien touché = pénalité. | <img src="docs/screenshots/jeux/pr_crMultiple.jpg" width="200"> |
| **Bob's 27** | Départ à 27, D1 à D20 puis double bull : + le double à chaque touche, - sa valeur si aucune. Options Hard et doubles pairs. | <img src="docs/screenshots/jeux/pr_bobs27.jpg" width="200"> |
| **Finition 121** | Finis 121 en Double Out en 9 fléchettes : réussi = +1, raté = -1. Le premier à 125 gagne. | <img src="docs/screenshots/jeux/pr_checkout121.jpg" width="200"> |
| **Spider** | Abats des araignées en ramenant leur nombre à 0 pile, avec bonus. 15 manches. | <img src="docs/screenshots/jeux/pr_spider.jpg" width="200"> |
| **Pirates** | Bull seulement : un navire coule tous les 200 points, puis chance au trésor. 15 manches. | <img src="docs/screenshots/jeux/pr_pirates.jpg" width="200"> |
| **Contre la montre** | Finis ton 01 le plus vite possible : le chrono tourne pendant tes tours, le meilleur temps gagne. | <img src="docs/screenshots/jeux/pr_timeAttack.jpg" width="200"> |
| **Tour d'horloge** | La cible devient une horloge dorée : pars de midi (le 20) et fais le tour dans le sens des aiguilles jusqu'à revenir au 20. Les cadrans s'allument, l'aiguille avance ; le moins de fléchettes possible. Option doubles ou triples seulement. | <img src="docs/screenshots/jeux/pr_clockTour.jpg" width="200"> |

### Party (36 jeux)

![Party](docs/screenshots/party.jpg)

Des jeux de soirée, la plupart à plusieurs.

| Jeu | Règle | Aperçu |
|---|---|---|
| **Fun Mission** | Une mission par manche (un triple, 60 points, le bull…). À 2 : mission réussie = une vie prise à l'adversaire. Seul : atteins 8. | <img src="docs/screenshots/jeux/pr_funMission.jpg" width="200"> |
| **All Fives** | Si le total de tes 3 fléchettes est un multiple de 5, tu marques total ÷ 5. Atteins l'objectif pile. | <img src="docs/screenshots/jeux/pr_allFives.jpg" width="200"> |
| **Beyond Top** | Fais plus que le joueur d'avant, sinon une vie en moins (6 vies). | <img src="docs/screenshots/jeux/pr_beyondTop.jpg" width="200"> |
| **Kick Down** | Course de 0 à 301 (ou 501) pile. Tomber sur le score d'un adversaire le renvoie à 0 ! Dépasser fait perdre des points. | <img src="docs/screenshots/jeux/pr_kickDown.jpg" width="200"> |
| **Two Line** | Bingo 5 × 5 : prends des numéros, reprends ceux des autres, fais 2 lignes. | <img src="docs/screenshots/jeux/pr_twoLine.jpg" width="200"> |
| **Shanghai** | Manche 1 = le 1, manche 2 = le 2… Simple + double + triple dans la manche = SHANGHAI, victoire immédiate. | <img src="docs/screenshots/jeux/pr_shanghai.jpg" width="200"> |
| **Hyper Bull** | Tout l'intérieur de l'anneau des triples vaut 50, le bull 75, le centre 100. 8 manches. | <img src="docs/screenshots/jeux/pr_hyperBull.jpg" width="200"> |
| **Cache-cache** | 12 fenêtres cachent 6 animaux gentils et 1 méchant : ouvre-les en touchant leur numéro. | <img src="docs/screenshots/jeux/pr_hideAndSeek.jpg" width="200"> |
| **Killer** | Chacun son numéro : deviens KILLER sur le tien, puis retire des vies aux autres. Le dernier en vie gagne. | <img src="docs/screenshots/jeux/pr_killer.jpg" width="200"> |
| **Treasure Hunt** | Chaque numéro cache un trésor ou un piège (crânes, grenade, voleurs). Manches à trésors doublés ou inversés. | <img src="docs/screenshots/jeux/pr_treasureHunt.jpg" width="200"> |
| **Morpion** | Grille de numéros : 4 marques pour prendre une case, aligne tes cases. | <img src="docs/screenshots/jeux/pr_ticTacToe.jpg" width="200"> |
| **Baseball** | 9 manches : manche 1 = le 1… Simple = 1 point, double = 2, triple = 3. | <img src="docs/screenshots/jeux/pr_baseball.jpg" width="200"> |
| **Golf** | Trou 1 = le 1… Ta meilleure fléchette compte : triple = 1 coup, double = 2, simple = 3, rien = 5. Le plus petit total gagne. | <img src="docs/screenshots/jeux/pr_golf.jpg" width="200"> |
| **Scram** | Une équipe ferme les numéros pendant que l'autre marque sur ceux encore ouverts, puis on échange. | <img src="docs/screenshots/jeux/pr_scram.jpg" width="200"> |
| **Football** | Touche le bull pour avoir le ballon, puis chaque double = un but. Le premier à 5 buts gagne. | <img src="docs/screenshots/jeux/pr_football.jpg" width="200"> |
| **Patate chaude** | Une bombe sur un numéro, avec une mèche : touche son numéro pour la passer. Si elle explose chez toi, une vie en moins. | <img src="docs/screenshots/jeux/pr_hotPotato.jpg" width="200"> |
| **Le Chat et la Souris** | À 2 : la souris fait le tour de la cible avec quelques cases d'avance, le chat doit la rattraper. | <img src="docs/screenshots/jeux/pr_catMouse.jpg" width="200"> |
| **Paint** | Chaque fléchette peint sa zone à ta couleur (et la vole aux autres) ; touche une zone à toi pour la protéger. | <img src="docs/screenshots/jeux/pr_paint.jpg" width="200"> |
| **Bowling** | 10 frames, 2 fléchettes pour faire tomber 10 quilles (T20 = strike), strikes et spares comme au bowling. 300 au maximum. | <img src="docs/screenshots/jeux/pr_bowling.jpg" width="200"> |
| **Cross** | Traverse la cible d'un bord à l'autre case après case (D11, grand 11, T11, petit 11, 25, bull, 25, petit 6, T6, grand 6, D6), horizontale, verticale ou au hasard. Le premier arrivé gagne ; en solo, bats ton record de fléchettes. | <img src="docs/screenshots/jeux/pr_cross.jpg" width="200"> |
| **Grand Prix** | Course de voitures : ton numéro fait avancer ta voiture, le bull donne un turbo, le numéro d'un adversaire lui fait faire un tête-à-queue. | <img src="docs/screenshots/jeux/pr_grandPrix.jpg" width="200"> |

Les jeux « arcade » ont chacun leur propre écran animé à la place de la cible (la cible reste en petit à côté) :

| Jeu | Règle | Aperçu |
|---|---|---|
| **Tir à la corde** | Chaque point tire la corde vers ton camp (gauche ou droite, en équipes à plus de 2). Le premier camp à son but gagne. | <img src="docs/screenshots/jeux/pr_tugOfWar.jpg" width="200"> |
| **Coffre-fort** | Un code de 10 à 50 par manche : descends-le à 0 pile en 3 fléchettes pour piller le coffre. En dessous : alarme. | <img src="docs/screenshots/jeux/pr_vault.jpg" width="200"> |
| **Fight Club** | 3 numéros chacun : frappe ceux des adversaires, soigne-toi sur les tiens, le bull touche tout le monde. Dernier debout gagne. | <img src="docs/screenshots/jeux/pr_fightClub.jpg" width="200"> |
| **Puissance 4** | Le numéro touché choisit la colonne (7-14-bull = 7e colonne) ; aligne 4 pions. | <img src="docs/screenshots/jeux/pr_connect4.jpg" width="200"> |
| **Serpents et échelles** | L'anneau fait avancer (bull 6 … double 1) ; échelles, serpents, case 100 pile. | <img src="docs/screenshots/jeux/pr_snakesLadders.jpg" width="200"> |
| **Boules** | Le cochonnet au centre, 1 fléchette chacun son tour : la boule la plus près gagne la mène. | <img src="docs/screenshots/jeux/pr_bowls.jpg" width="200"> |
| **Conquérant** | Prends les numéros voisins de tes régions, casse les boucliers adverses, tiens le hub (bull) pour attaquer partout. | <img src="docs/screenshots/jeux/pr_conqueror.jpg" width="200"> |
| **Test Match** | Le cricket (le sport) : au bâton, les points au-dessus de 40 sont des courses ; au lancer, le bull fait tomber les guichets. | <img src="docs/screenshots/jeux/pr_testMatch.jpg" width="200"> |
| **Snooker** | Une rouge (1-15) puis une couleur (16 à bull), puis les couleurs dans l'ordre ; une faute donne des points à l'adversaire. | <img src="docs/screenshots/jeux/pr_snooker.jpg" width="200"> |
| **8 Ball Pool** | 7 billes (numéros) chacun : tu gardes la main tant que tu en empoches, puis la 8 au bull. | <img src="docs/screenshots/jeux/pr_pool.jpg" width="200"> |
| **Poker Darts** | Chaque fléchette tire une carte (numéro = valeur, anneau = couleur, bull = joker) : 2 tours par donne pour faire la meilleure main de poker, le croupier distribue sur une vraie table de casino. | <img src="docs/screenshots/jeux/pr_pokerDarts.jpg" width="200"> |
| **Casse-mur** | Un mur neuf et 3 boulets par tour : là où tu vises sur la cible, tu touches le mur. Plus l'anneau est fort, plus le trou est gros ; fer et TNT dès la manche 2. | <img src="docs/screenshots/jeux/pr_wallBreaker.jpg" width="200"> |
| **Zombies** | Coopératif : abats chaque zombie en touchant sa cible exacte (T17, D8…) avant qu'il morde la base. | <img src="docs/screenshots/jeux/pr_zombies.jpg" width="200"> |
| **Tir aux canards** | Stand de fête foraine : 3 rangées de canards numérotés défilent ; simple = devant (10), double = milieu (20), triple = fond (30), canard d'or ×2, bull = tous les canards d'or. 3 canards dans le tour = carton plein. | <img src="docs/screenshots/jeux/pr_duckShoot.jpg" width="200"> |
| **Envahisseurs** | Coopératif : les envahisseurs descendent en 8 colonnes numérotées ; simple = le plus bas, double = les 2 plus bas, triple = laser sur toute la colonne, 25 = soucoupe, bull = bombe. Au sol : un bouclier en moins. | <img src="docs/screenshots/jeux/pr_invaders.jpg" width="200"> |
| **Nine Lives** | Du 1 au 20 dans l'ordre, 3, 5 ou 9 vies : une volée sans avancer coûte une vie. Le premier au bout du 20 gagne, ou le dernier en vie. | <img src="docs/screenshots/jeux/pr_nineLives.jpg" width="200"> |

**Poker Darts** : chaque fléchette tire une carte (numéro = valeur, de l'as au roi ; anneau = couleur : simple intérieur ♣, triple ♦, simple extérieur ♥, double ♠ ; 25 et bull = joker). Le 14 au 20 brûle la carte. Sur la cible, chaque case encore jouable porte son symbole, les cartes déjà tirées s'éteignent et l'as, le valet, la dame et le roi sont posés sur le 1, le 11, le 12 et le 13. Après 2 tours, abattage : jetons selon la main (paire 10 … quinte flush royale 150) et +50 à la meilleure main (départagée à la hauteur, puis aux cartes restantes). L'abattage reste affiché jusqu'à la fléchette suivante.

| Une donne en cours | L'abattage |
|---|---|
| ![Poker Darts](docs/screenshots/poker.jpg) | ![Abattage](docs/screenshots/poker_abattage.jpg) |

**Casse-mur** : un mur neuf de 63 briques et 3 boulets par tour ; l'endroit visé sur la cible est l'endroit touché sur le mur. Simple = 2 briques, double = une croix, triple ou 25 = un carré, bull = un gros losange. Brique 10, fer 30 (il faut 2 coups ou un coup fort), TNT 20 qui fait sauter ses voisines en chaîne ; +100 et tour fini quand le mur tombe.

![Casse-mur](docs/screenshots/casse_mur.jpg)

| Tir aux canards | Envahisseurs |
|---|---|
| ![Tir aux canards](docs/screenshots/canards.jpg) | ![Envahisseurs](docs/screenshots/envahisseurs.jpg) |

### Joueurs virtuels et invités

- **Invité** : joue sans compte et sans stats.

## Préparer une partie

Chaque tuile ouvre un **tableau de configuration** en 3 colonnes, aux couleurs du jeu :

- **Choisir le jeu** : tuiles en bandes de couleur, en dégradé du haut vers le bas de la liste.
- **Règles** : les réglages du jeu choisi, avec un résumé des règles.
- **Joueurs** : l'ordre de jeu (à glisser), les équipes A / B, **AJOUTER** (mes joueurs, invité, joueur virtuel, nouveau compte ; les joueurs déjà dans la partie sont affichés en pastilles en haut de la fenêtre) et la corbeille pour tout vider.
- **★ FAVORI** : garde le jeu et ses règles, à retrouver en un toucher dans la ligne FAVORIS.
- Le bandeau du bas résume la partie et lance le jeu.

Chaque famille de jeux a son propre **thème** (arène pour le 01, ardoise pour le Cricket, confettis pour la Party…), qui suit jusque dans la partie et sur la TV.

## Pendant la partie

- **Cible animée** : fléchettes plantées et numérotées à la couleur du joueur, cases à viser éclairées, effets lumineux sur les numéros (simple, double, triple, bull, bust, victoire).
- **Fins conseillées** en 01, avec la zone à viser sur la cible.
- **Bandeau « AU TOUR DE … »** avec la photo et la couleur du joueur, et son **son du tour**.
- **Adversaires virtuels** : 9 personnages de niveau fixe (du grand débutant au Boss) à battre l'un après l'autre pour débloquer le suivant. Ils visent vraiment (fins conseillées en 01, numéros à fermer au Cricket, cibles des entraînements) et jouent tout seuls quand c'est leur tour ; un petit robot à côté de leur nom les repère.
- **Intro de chaque partie** façon retransmission TV : jeu, règles, nombre de joueurs et ordre de jeu (désactivable dans les options).
- **Vidéos** pour les coups (Triple 20, Bull, Double Bull) et les récompenses (Low Ton, High Ton, Ton 80, Hat Trick, 3 in the Black, 3 in a Bed, White Horse), en plusieurs styles tirés au hasard (vidéos d'origine + 3 styles en motion design avec bruitages : Impact, Synth, Or).
- **Annuler** revient en arrière, **Raté** compte une fléchette hors cible.
- **AUTO** : passe au joueur suivant tout seul 5 s après la 3e fléchette.
- **Écran de victoire** : podium illustré (3e, 2e puis 1er), nom du gagnant, confettis et foule, puis les **résultats** (moyennes, MPR, meilleures manches, **REJOUER** ou **MENU PRINCIPAL**). Aussi sur la TV.

![Victoire](docs/screenshots/victoire.jpg)
- **Reprise** : une partie coupée (appli fermée, téléphone éteint) est proposée au lancement suivant.
- **Hors ligne** : les stats des parties jouées sans internet sont gardées et envoyées dès que le serveur revient (pastille nuage sur l'accueil).
- Une partie jouée à la maison avec un compte peut être **regardée en direct** par les autres joueurs (voir [Jeu en ligne](#jeu-en-ligne)).

## Joueurs, stats et rangs

- **Comptes** : pseudo + code à 4 chiffres, gardés sur le téléphone, utilisables sur plusieurs téléphones. Le **profil principal** (★) est celui qui apparaît en ligne.
- **Fiche d'un joueur**, en 3 onglets :
  - **STATS** : 01 (parties, victoires, moyenne, fléchettes, meilleure fin, meilleure manche, 100+, 180), Cricket (parties, victoires, MPR, meilleure manche), meilleurs scores d'entraînement, et le **rang détaillé** (anneaux 01 / général / Cricket, PPR / MPR sur 80 % et 100 % des parties, ce qu'il faut pour le rang suivant, courbe, historique complet des parties).
  - **PERSONNALISER** : photo (galerie, appareil photo ou 30 avatars dessinés), couleur (16, dont arc-en-ciel), son du tour (21 sons ou sa propre voix enregistrée), cible préférée, prononciation du pseudo par l'annonceur, profil principal, retirer du téléphone.
  - **PARTIES** : les dernières parties.
- **Rangs façon GranBoard** : de C à GM, avec une note sur 20 (« C 3,78 »), affichés à côté du nom dans tous les jeux.
- **Ma page** (tuile de l'accueil, ou toucher un joueur dans les classements / En ligne : n'importe quel joueur) :
  - **Progression** : rangs façon GranBoard, courbes partie après partie (moyenne 01, MPR) avec moyenne glissante et évolution sur 5 parties, records (meilleure moyenne, meilleur MPR, plus haute fin / manche, meilleur 501 / 301 en fléchettes, 180, série de victoires), tableau mois par mois.
  - **Stats** : général, 01 (moyenne, 9 premières fléchettes, % de doubles de fin, legs gagnés, 60+ / 100+ / 140+ / 180, busts), Cricket (MPR, 5 / 7 / 9 marques, marques par manche), entraînement et Party ; filtres par période (7 / 30 / 90 jours) et par jeu.
  - **Cible** : carte de chaleur des segments touchés, répartition simples / doubles / triples / 25 / bull / ratées, zones et numéros les plus touchés.
  - **Parties** : historique filtré par jeu ; toucher une partie = son détail, manche par manche et fléchette par fléchette, avec la carte de chaque joueur.
  - Les fléchettes sont gardées depuis la v0.6.38 (les parties d'avant n'ont que leurs totaux).
- **Classements** (bouton STATS) : rang, victoires, moyenne, 180, meilleure fin, meilleure manche, MPR, victoires au Cricket, chaque jeu d'entraînement et de Party ; filtres TOUS / MES JOUEURS / AMIS. Toucher un joueur ouvre ses stats.
- **Mes réglages sur mon compte** : thème, cible, son, favoris, fond d'écran… sauvegardés sur le compte et proposés sur un nouveau téléphone.

## Jeu en ligne

![En ligne](docs/screenshots/en_ligne.jpg)

- **Liste + fiche** : rubriques à gauche (À TRAITER, EN LIGNE, AMIS, TOUS, SALONS, RENDEZ-VOUS, MON PROFIL), joueurs au milieu avec leur état (libre, en partie, ne pas déranger, vu il y a…) et leur rang, et à droite la fiche du joueur choisi avec toutes les actions.
- **Amis** : demandes d'ami, bilan face à face (victoires / défaites), titres gagnés (Roi du 180, Finisseur de légende…).
- **DÉFIER** un joueur libre : 1 contre 1 ou **2 contre 2** (une maison par équipe), au jeu de ton choix ; l'autre a 45 s pour accepter. **REVANCHE** à la fin.
- **PRÉVENIR** un joueur absent que tu veux jouer, ou lui proposer un **rendez-vous**.
- **REGARDER** la partie d'un joueur en direct, en ligne ou à la maison.
- **Salons** de 2 à 4 cibles (maisons), publics ou privés sur invitation, avec plusieurs joueurs par maison.
- **Mon profil** : ta phrase de profil, **Ne pas déranger**, état de la cible.
- **Bloquer** un joueur : il ne peut plus te défier ni te regarder.
- **Vidéo** : la caméra de chaque adversaire dans une vignette déplaçable (caméra, micro, caméra arrière). Elle passe en direct entre les téléphones (WebRTC) et, si besoin (4G, certaines box), par le relais TURN du serveur maison : voir `tools/turn/README.md`.

## Tournois

![Tournois](docs/screenshots/tournois.jpg)

- **À la maison** : 2 à 16 joueurs (comptes et invités), tableau à élimination directe, matchs joués à la suite sur la même cible, tableau affiché sur la TV.
- **En ligne** : 4, 8 ou 16 places, chacun chez soi ; inscriptions, tirage, bannière « TON MATCH » pour défier ton adversaire, vainqueur envoyé automatiquement.
- Jeu des matchs au choix à la création : 01, Cricket ou Medley.

## Écran TV

Installe le même APK sur l'Android TV, ou passe une tablette en « mode écran » : elle affiche un code. Sur le téléphone : bouton **TV** › entre le code.

**Box Android TV sans téléphone** : sur l'écran du code, « UTILISER CETTE BOX SANS TÉLÉPHONE » ; la box se connecte alors elle-même à la cible et toute l'appli se pilote à la **télécommande** (flèches, cadre doré autour de l'élément choisi, OK, Retour ; en partie OK = SUIVANT ; code PIN avec les chiffres de la télécommande). Retour en mode écran : bouton TV › « CET APPAREIL DEVIENT UN ÉCRAN ».

- L'écran montre la partie en grand, les bandeaux, les vidéos, le joueur suivant (« ENSUITE ») et les fins conseillées.
- Quand l'appli est quittée ou mise en arrière-plan sur le téléphone, l'écran revient à l'attente ; la partie revient au retour dans l'appli.
- **Écran d'attente** : tous les jeux en 2 colonnes qui défilent vers le haut au milieu, classements du serveur et dernières parties des joueurs du téléphone.
- **Plusieurs écrans** à la fois (TV + tablette…), reliés par le serveur et par le **Wi-Fi local**, même sans internet.
- **Le son sort sur** le téléphone, un ou plusieurs écrans.
- **Caméra sur un écran** : filmer la cible avec la tablette ou le téléphone et l'afficher sur la TV (coin ou plein écran).
- Réglages pour les TV peu puissantes : animations allégées, moteur de rendu Skia, vidéos en décodage logiciel.

## Personnalisation

| | |
|---|---|
| **Fonds illustrés partout** (plus de choix de thème depuis la v0.6.35) : chaque jeu a le sien (01, Cricket, Medley, Entraînement, Party, Bowling, Golf, Football, Chat et Souris, Paint, Contre la montre, Grand Prix), les menus aussi (accueil = grande salle de finale, Tournois, En ligne, Options, et un bar à fléchettes pour Joueurs / Classements / Stats / écran d'attente TV). Fonds animés (zoom lent), figés sur la TV en affichage allégé. | ![Thèmes](docs/screenshots/themes.jpg) |
| **Habillage en verre** (v0.6.42) : panneaux, tuiles, bandeaux et boutons en verre transparent, le fond illustré passe au travers, avec un liseré blanc et un reflet clair ; la ligne choisie et le joueur en cours en verre teinté. Version sans flou, fluide aussi sur la TV. | ![Verre](docs/screenshots/verre.jpg) |
| **15 cibles** : Réaliste, Classique, Pub en bois, Électro, Néon, Or noir, Glace, Sakura, Braise, Océan, Toxique, Royal, Rubis, Émeraude, Rétro 70. Une cible générale, et une cible par joueur qui le suit sur tous les téléphones, la TV et en ligne. Animation du contour au choix (Options, ou Ma page › Personnaliser). | ![Cibles](docs/screenshots/cibles.jpg) |

## Son et annonceur

![Son](docs/screenshots/son.jpg)

- **Le son sort sur** : un ou plusieurs appareils (téléphone, TV, tablette).
- **Annonceur** en voix française enregistrée : scores, ce qu'il reste, bust, joueur suivant, victoire, fins (« Fin à 120 », « Plus haute fin de la soirée »), 180 de la soirée, « Match point », « X prend la tête ! ».
- **Annoncer chaque fléchette** (« Triple 20 », « double 16 », « raté »…), **Annoncer le joueur** (« Ana, à toi »), **Commentaires et chambrage**.
- Pseudos lus par la synthèse vocale, avec la prononciation choisie dans la fiche du joueur.
- **Bruitages** et **musique des menus** (5 morceaux enchaînés au hasard, le même sur le téléphone et la TV).

| Fichier | Quand |
|---|---|
| `assets/sounds/*.ogg` | Bruitages (fléchette, double, triple, bull, bust, ton, 180, victoire) |
| `assets/sounds/turn/*.ogg` | Sons du tour des joueurs (21) |
| `assets/music/menu1.ogg` … `menu5.ogg` | Musique des menus (morceaux Pixabay) |
| `assets/voice/` | Annonces enregistrées (`tools/make_voice.py`, voix Piper) |
| `assets/hits/` | Vidéos des coups T20 / Bull / Double Bull (`tools/make_hits.sh`, motion design : `tools/motion_hits/make.py`) |
| `assets/awards/` | Vidéos des récompenses (Ton 80, Hat Trick, 3 in the Black… ; motion design : `tools/motion_hits/make.py`) |

## Options et outils

La tuile **OPTIONS** regroupe les joueurs du téléphone et tous les réglages :

- **Thème**, **style de cible**, **son**, **écran TV**.
- **Cible** : choix de la GranBoard ou de la VDarts, **calibration** (pour une cible qui ne donne pas les bons numéros), **diagnostic** des trames Bluetooth.
- **Lumières de la 3s** : la cible s'allume selon le jeu (numéros à viser, bust, 180, victoire), animation d'attente sur les numéros hors partie, couleur des numéros réglable).
- **Animation du contour de la cible** : 12 styles au choix dans les options (comète rapide, double comète, chenillard, arc-en-ciel…), aussi sur l'écran TV.
- **Partager l'appli** : QR code ou SMS avec le lien de la dernière version.
- **Mise à jour** : la dernière version GitHub est vérifiée au lancement et s'installe depuis l'appli.

## Serveur

Stats, rangs, classements, photos, sons, cibles des joueurs, réglages, écran TV, jeu en ligne, amis, salons, tournois et parties en direct sont sur le serveur maison (PostgreSQL + PostgREST, partagé avec Pixel Trade, objets préfixés `gb_`). Fichiers SQL dans `sql/`, à lancer dans l'ordre (tous relançables) :

1. `2026-11-11_comptes_stats.sql`
2. `2026-11-11_salon_tv.sql`
3. `2026-11-11_cricket.sql`
4. `2026-11-11_entrainement.sql`
5. `2026-11-11_photo_son.sql`
6. `2026-11-12_en_ligne.sql`
7. `2026-11-12_rangs.sql`
8. `2026-11-12_tournois.sql`
9. `2026-11-13_double.sql`
10. `2026-11-13_cible.sql`
11. `2026-11-13_camera_ecran.sql`
12. `2026-11-15_reglages.sql`
13. `2026-11-15_amis.sql`
14. `2026-11-15_social.sql`
15. `2026-11-17_historique.sql`
16. `2026-11-17_salons.sql`
17. `2026-11-18_volatile.sql`
18. `2026-11-18_direct.sql`
19. `2026-12-01_ma_page.sql`

`psql -U postgres -d postgres -f fichier.sql`

## Build

- En local : `flutter run`
- APK : onglet **Actions → APK Android → Run workflow** (« publier » coché = release GitHub, proposée en mise à jour dans l'appli).
- Nouveautés de chaque version : `CHANGELOG.md`.
