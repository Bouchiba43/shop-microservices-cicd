#!/usr/bin/env bash
# Creates report.pdf from report/report.md. Only Docker is needed.
set -euo pipefail
cd "$(dirname "$0")/.."

docker run --rm --user "$(id -u):$(id -g)" --network none -e HOME=/tmp \
  -v "$PWD:/data:z" pandoc/typst:3.14.0.0-alpine report/report.md --output report.pdf \
  --resource-path=.:report --pdf-engine=typst \
  -V papersize=a4 -V fontsize=10pt -V margin.x=2cm -V margin.y=1.8cm

if grep -q TODO report/report.md; then
  echo "report.pdf created, but the text still has TODO:"
  grep -n TODO report/report.md
fi
