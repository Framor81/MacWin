.PHONY: app run test

test:
	swift test

app:
	scripts/build-app.sh dist
	python3 scripts/check-release.py dist

run: app
	open dist/MacWin.app
