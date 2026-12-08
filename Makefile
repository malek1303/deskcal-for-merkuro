PLUGIN_ID := io.github.malek1303.merkurocalendar
VERSION := $(shell python3 -c "import json; print(json.load(open('package/metadata.json'))['KPlugin']['Version'])")
PLASMOID_FILE := $(PLUGIN_ID)-$(VERSION).plasmoid
QMLLINT := $(shell if [ -x /usr/lib/qt6/bin/qmllint ]; then echo /usr/lib/qt6/bin/qmllint; elif command -v qmllint6 >/dev/null 2>&1; then echo qmllint6; else echo qmllint; fi)

.PHONY: install dev update test lint preview package uninstall

install:
	./setup.sh

dev:
	./setup.sh --dev

update:
	./update.sh

test:
	python3 -m unittest discover -s tests -v

lint:
	$(QMLLINT) -I /usr/lib/qt6/qml package/contents/config/config.qml package/contents/ui/*.qml

preview:
	plasmawindowed $(PLUGIN_ID)

package:
	python3 -c "import pathlib, zipfile; root = pathlib.Path('package'); zf = zipfile.ZipFile('$(PLASMOID_FILE)', 'w', zipfile.ZIP_DEFLATED); [zf.write(p, p.relative_to(root)) for p in sorted(root.rglob('*')) if p.is_file() and '__pycache__' not in p.parts and p.suffix != '.pyc']; zf.close(); print('Built $(PLASMOID_FILE)')"

uninstall:
	./uninstall.sh
