#!/bin/sh
# Converts the game's sounds from their Ogg Vorbis sources to AAC (.m4a), which iOS can play.
#
#     sh Tools/convert_sounds.sh <kenney ui-audio folder> <kenney donation folder> <music folder>
#
# Run from the repository root; needs ffmpeg. The sources:
#   - Kenney's UI Audio pack (kenney_ui-audio/Audio), CC0, from kenney.nl.
#   - Kenney's donation pack's sound previews ("Kenney Donation version 1b/Sounds previews"), CC0.
#   - "Ballooning" (Ballooning_Looping.mp3) by Eric Matyas, soundimage.org/quiet-peaceful-mellow,
#     which must be credited: the app's page in the Settings app does.
set -eu

ui=$1
donation=$2
music=$3
out=PatchworkDispatch.swiftpm/Sources/AppModule/Resources/Sounds
mkdir -p "$out"

# name  source
while read -r name source; do
    ffmpeg -nostdin -loglevel error -y -i "$source" -ac 1 -ar 44100 -c:a aac -b:a 96k "$out/$name.m4a"
    echo "$name.m4a  <-  $source"
done <<EOF
move $donation/Interface Sounds/tick_002.ogg
turn $donation/Whoosh Sounds/whoosh_medium_001.ogg
pick $donation/Retro Sounds/collect_000.ogg
drop $donation/Interface Sounds/drop_002.ogg
lever $ui/switch7.ogg
blocked $donation/Interface Sounds/error_004.ogg
won $donation/Retro Sounds/powerUp_000.ogg
place $donation/Interface Sounds/select_002.ogg
remove $ui/click3.ogg
tap $ui/click1.ogg
EOF

# The music stays in stereo, at a higher rate.
ffmpeg -nostdin -loglevel error -y -i "$music/Ballooning_Looping.mp3" -ar 44100 -c:a aac -b:a 128k "$out/music.m4a"
echo "music.m4a  <-  $music/Ballooning_Looping.mp3"
