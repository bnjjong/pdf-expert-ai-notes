#!/bin/zsh
set -eu
source_dir="${0:A:h}"
output_dir="${1:-$source_dir}"
app="$output_dir/PDF Expert AI Notes.app"
mkdir -p "$app/Contents/MacOS"
cp "$source_dir/Info.plist" "$app/Contents/Info.plist"
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -parse-as-library -O \
    "$source_dir/AICommand.swift" "$source_dir/AIModelCatalog.swift" "$source_dir/PageSummary.swift" \
    "$source_dir/PDFExpertIntegration.swift" "$source_dir/PDFExpertAINotes.swift" -o "$app/Contents/MacOS/PDFExpertAINotes"
codesign --force --sign - "$app"
