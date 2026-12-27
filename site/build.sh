#!/bin/sh
# Puts the site for Netlify together in dist/: the home page from here, and docs/ with the forecast as forecast.html.
set -e
cd "$(dirname "$0")/.."
rm -rf dist
cp -R docs dist
mv dist/index.html dist/forecast.html
cp -R site/index.html site/home.css site/home.js site/art site/img dist/
# the forecast's footer gets a way back to the home page, which GitHub Pages does not have
grep -q '<p><a href="privacy.html">Privacy</a>' dist/forecast.html
sed 's|<p><a href="privacy.html">Privacy</a>|<p><a href="./">Home</a> · <a href="privacy.html">Privacy</a>|' dist/forecast.html > dist/forecast.tmp
mv dist/forecast.tmp dist/forecast.html
# the forecast itself, most of what a visit weighs, comes straight from our own server: Netlify's free plan counts every
# gigabyte it hands on and closes the site when they are used up
# (when that does not answer, from the copy on GitHub Pages)
grep -q "^const FROM = \[''\];" dist/forecast.html
sed "s#^const FROM = \[''\];#const FROM = ['https://data.fishforecast.app/', 'https://tutubanas.github.io/surf-calendar-plugin/'];#" dist/forecast.html > dist/forecast.tmp
mv dist/forecast.tmp dist/forecast.html
# new calendar subscriptions go to that server too; the old addresses on GitHub Pages go on answering
grep -q "^const BASE = D.feed_base || " dist/forecast.html
sed "s#^const BASE = D.feed_base || .*#const BASE = 'https://data.fishforecast.app/';#" dist/forecast.html > dist/forecast.tmp
mv dist/forecast.tmp dist/forecast.html
# and the home page's own look at today
grep -q "^fetch('today.json')" dist/home.js
sed "s#^fetch('today.json')#fetch('https://data.fishforecast.app/today.json')#" dist/home.js > dist/home.tmp
mv dist/home.tmp dist/home.js
# the site in dist has none of the forecast's own files
rm -rf dist/data.js dist/ski.js dist/today.json dist/surf.ics dist/cal
# the photographs of the beaches come from our server too (server/deploy.sh puts them there), a quarter of a megabyte each: they stay out of dist, only the words about them are in it
rm -f dist/about/*.webp
grep -q "^const PHOTOS = 'about/';" dist/forecast.html
sed "s|^const PHOTOS = 'about/';|const PHOTOS = 'https://data.fishforecast.app/about/';|" dist/forecast.html > dist/forecast.tmp
mv dist/forecast.tmp dist/forecast.html
# a browser keeps what it has: the page asks for its own files under a name that changes with them, so that a new page
# never comes with an old style or script
v=$(cat site/home.css site/home.js site/art/*.js site/art/*.gz site/img/* | cksum | cut -d' ' -f1)
for f in index.html home.js art/bay.js art/app.js; do
  sed -E "s#(home\.css|\./flow\.js|home\.js|art/bay\.js|art/folk\.js|\./folk\.js|\./gear\.js|art/gear\.js|art/flow\.js|art/cams\.js|art/app\.js|swell\.json\.gz|model\.bin\.gz|img/[a-z0-9]+\.webp)([\"'])#\1?v=$v\2#g" "dist/$f" > dist/f.tmp
  mv dist/f.tmp "dist/$f"
done
