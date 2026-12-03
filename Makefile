.PHONY: doctor list package test

PYTHON ?= python3

doctor:
	PYTHONPATH=src $(PYTHON) -m macwin doctor

list:
	PYTHONPATH=src $(PYTHON) -m macwin list

test:
	PYTHONPATH=src $(PYTHON) -m unittest discover

package:
	$(PYTHON) -m build
	$(PYTHON) scripts/check-release.py dist --write-checksums
