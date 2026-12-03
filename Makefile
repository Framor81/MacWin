.PHONY: checkpoints doctor list package setup-guide state test

PYTHON ?= python3

doctor:
	PYTHONPATH=src $(PYTHON) -m macgamebridge doctor

checkpoints:
	PYTHONPATH=src $(PYTHON) -m macgamebridge checkpoints

list:
	PYTHONPATH=src $(PYTHON) -m macgamebridge list

setup-guide:
	PYTHONPATH=src $(PYTHON) -m macgamebridge tooling

state:
	PYTHONPATH=src $(PYTHON) -m macgamebridge state

test:
	PYTHONPATH=src $(PYTHON) -m unittest discover

package:
	$(PYTHON) -m build
	$(PYTHON) scripts/check-release.py dist --write-checksums
