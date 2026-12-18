#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
archive=$(npm pack --silent --pack-destination "$work")
cd "$work"
npm install --ignore-scripts --no-audit --no-fund "$work/$archive"
node -e 'require("node:assert/strict").equal(typeof require("etch").Board, "function")'
./node_modules/.bin/etch help | grep 'USAGE:'
./node_modules/.bin/etch stats node_modules/etch/examples/stm32_sensor_hub.coffee > board.json
node -e '
  const { equal } = require("node:assert/strict");
  const board = require("./board.json");
  equal(board.name, "stm32_sensor_hub");
  equal(board.layerCount, 4);
  equal(board.componentCount, 13);
'
