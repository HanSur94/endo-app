#!/bin/sh
# Xcode Cloud: EndoApp.xcodeproj is generated from project.yml (XcodeGen) and gitignored by design.
set -e
brew install xcodegen
cd "$CI_PRIMARY_REPOSITORY_PATH"
xcodegen generate
