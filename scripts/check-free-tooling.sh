#!/bin/sh
set -eu

PYTHONPATH=src python3 -m macgamebridge doctor
printf '\n'
PYTHONPATH=src python3 -m macgamebridge tooling
