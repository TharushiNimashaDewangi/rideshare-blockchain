#!/bin/bash
# Run this after every `truffle migrate` so the FastAPI backend
# (rideshare_api/) picks up the freshly deployed contract addresses.
# blockchain_service.py reads artifacts from rideshare_api/build/contracts/,
# which is a separate copy from blockchain/build/contracts/ (not a symlink) —
# this script keeps them in sync.
set -euo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/build/contracts"
DEST="$(cd "$(dirname "${BASH_SOURCE[0]}")/../rideshare_api" && pwd)/build/contracts"
mkdir -p "$DEST"
cp "$SRC"/RideRecord.json "$SRC"/TrustLedger.json "$SRC"/Migrations.json "$DEST"/
echo "Synced contract artifacts: $SRC -> $DEST"
