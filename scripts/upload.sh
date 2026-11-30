#!/bin/bash
#scp $HOME/plots/*js geoscents.net:~/plots/
#scp $HOME/plots/*html geoscents.net:~/plots/
#scp $HOME/plots/*css geoscents.net:~/plots/
#scp $HOME/plots/*jpg geoscents.net:~/plots/
#for i in $HOME/plots/*.gif; do
#    [ -f "$i" ] || break
#    [[ $(find $i -type f -size +1000000c 2>/dev/null) ]] && echo "compress $i" && gifsicle -i $i -O3 --colors 256 -o $i || echo "$i already compressed!"
#done
#scp $HOME/plots/*gif geoscents.net:~/plots/

rsync -avzh $HOME/plots/flags/* root@geoscents.net:~/plots/flags/
# Plot data goes to the server gzipped (~10x smaller); geoscents serves the .js.gz with Content-Encoding: gzip.
# Only recompress files that changed since their .gz was made.
find $HOME/plots -maxdepth 1 -name '*.js' -print0 | while IFS= read -r -d '' f; do
    [ "$f.gz" -nt "$f" ] || gzip -kf "$f"
done
rsync -avzh $HOME/plots/*.js.gz root@geoscents.net:~/plots/
rsync -avzh $HOME/plots/*html root@geoscents.net:~/plots/
rsync -avzh $HOME/plots/*css root@geoscents.net:~/plots/
rsync -avzh $HOME/plots/*jpg root@geoscents.net:~/plots/
rsync -avzh $HOME/plots/*png root@geoscents.net:~/plots/
rsync -avzh $HOME/plots/growth.png root@geoscents.net:~/plots/
rsync -avzh $HOME/geoscents/resources/maps/*_terrain.png root@geoscents.net:~/plots/
rsync -avzh $HOME/geoscents/resources/maps/vaticancity_satellite.png root@geoscents.net:~/plots/
#rsync -avzh $1/plots/*gif geoscents.net:~/plots/

