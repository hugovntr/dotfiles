#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: pdfxs /path/to/input.pdf" >&2
  exit 2
fi

input=$1

if [[ ! -f "$input" ]]; then
  echo "Error: file not found: $input" >&2
  exit 1
fi

if ! command -v gs >/dev/null 2>&1; then
  echo "Error: Ghostscript (gs) is not installed or not in PATH." >&2
  exit 1
fi

dir=$(dirname -- "$input")
file=$(basename -- "$input")

case "$file" in
*.[Pp][Dd][Ff]) stem=${file%.[Pp][Dd][Ff]} ;;
*)
  echo "Error: input filename must end in .pdf" >&2
  exit 1
  ;;
esac

output="$dir/$stem.xs.pdf"

if [[ -e "$output" ]]; then
  echo "Error: output already exists: $output" >&2
  exit 1
fi

gs -sDEVICE=pdfwrite -dCompatibilityLevel=1.4 -dPDFSETTINGS=/ebook -dNOPAUSE -dQUIET -dBATCH -sOutputFile="$output" "$input"

echo "Output: $output"
