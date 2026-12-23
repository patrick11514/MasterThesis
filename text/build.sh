#!/bin/bash
set -e

# Define the main LaTeX file (without extension)
MAIN_FILE="MasterThesis"

# Function to compile LaTeX
build() {
    echo "Compiling $MAIN_FILE.tex..."
    pdflatex --shell-escape -interaction=nonstopmode -halt-on-error "$MAIN_FILE.tex"

    biber "$MAIN_FILE"
    pdflatex --shell-escape -interaction=nonstopmode -halt-on-error "$MAIN_FILE.tex"
    pdflatex --shell-escape -interaction=nonstopmode -halt-on-error "$MAIN_FILE.tex"

    echo "Compilation finished."
}

# Function to watch files and recompile on change
watch() {
    echo "Watching for changes in **/*.tex and *.bib files..."

    if command -v inotifywait &> /dev/null; then
        # Linux: use inotifywait
        inotifywait -m -r -e modify --exclude '\.git/' --format "%w%f" . | \
            grep --line-buffered -E '\.tex$|\.bib$' | \
            while read FILE; do
                echo "File $FILE change detected, rebuilding..."
                touch .trigger
            done &
        PID=$(pgrep -f "inotifywait -m -r -e modify")

        # Wait for ctrl+c
        trap 'echo "Stopping watch..."; kill $PID; echo "Killed $PID!"' EXIT

        while true; do
            sleep 1
            if [[ -f .trigger ]]; then
                rm .trigger
                build
            fi
        done
    else
        echo "Error: Neither inotifywait nor fswatch is installed. Install one of them to enable watch mode."
    fi
}

# Check command-line arguments
if [[ "$1" == "--watch" ]]; then
    watch
else
    build
fi
