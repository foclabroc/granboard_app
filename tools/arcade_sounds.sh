#!/bin/sh
# Sons des jeux Party arcade (sources Pixabay, téléchargées dans <src>/foc_<nom>.mp3).
# Début silencieux coupé, durée max, fondu de sortie, crête à -3 dB, ogg mono.
#   sh tools/arcade_sounds.sh <src> assets/sounds/arcade
src=$1; out=$2
one() { # nom durée_max
  f="$src/foc_$1.mp3"
  peak=$(ffmpeg -i "$f" -af "silenceremove=start_periods=1:start_threshold=-45dB,atrim=0:$2,volumedetect" -f null - 2>&1 | grep max_volume | awk '{print $5}')
  gain=$(python3 -c "print(-3 - ($peak))")
  ffmpeg -y -loglevel error -i "$f" -ac 1 -af "silenceremove=start_periods=1:start_threshold=-45dB,atrim=0:$2,afade=t=out:st=$(python3 -c "print(max(0,$2-0.25))"):d=0.25,volume=${gain}dB" -c:a libvorbis -q:a 4 "$out/ar_$1.ogg"
}
one punch1 1.0; one punch2 0.8; one punch3 1.0; one bell 2.5; one crowd 2.4
one rope 1.2; one pool_hit 0.8; one pocket 0.6; one engine 2.0; one boost 1.5
one tire 1.0; one chip 0.7; one click 0.5; one vault 2.5
one alarm 1.6; one thud 1.0; one bat 2.5; one wood 1.0; one hiss 1.8
one levelup 1.3; one horn 3.0; one sword 1.2
one cannon 1.2; one explosion 1.8; one bricks 1.6; one clang 1.2
one pk_deal 0.5; one pk_flip 0.6; one pk_shuffle 2.2; one pk_allin 1.0; one pk_chips 0.8; one pk_win 3.5
one dk_cork 0.6; one dk_quack 0.7; one dk_splash 1.2; one dk_ding 1.2; one dk_bell 0.7
one iv_laser 0.45; one iv_laser2 0.8; one iv_boom 0.6; one iv_bigboom 2.0; one iv_ufo 1.7
