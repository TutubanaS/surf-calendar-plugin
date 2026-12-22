#!/bin/sh
# Puts the site for Netlify together in dist/: the home page from here, and docs/ with the forecast as forecast.html.
set -e
cd "$(dirname "$0")/.."
rm -rf dist
cp -R docs dist
mv dist/index.html dist/forecast.html
cp -R site/index.html site/img dist/
# the forecast's footer gets a way back to the home page, which GitHub Pages does not have
grep -q '<p><a href="privacy.html">Privacy</a>' dist/forecast.html
sed 's|<p><a href="privacy.html">Privacy</a>|<p><a href="./">Home</a> · <a href="privacy.html">Privacy</a>|' dist/forecast.html > dist/forecast.tmp
mv dist/forecast.tmp dist/forecast.html
