PLUGIN_ID := io.github.malek1303.merkurocalendar
QMLLINT := $(shell if [ -x /usr/lib/qt6/bin/qmllint ]; then echo /usr/lib/qt6/bin/qmllint; elif command -v qmllint6 >/dev/null 2>&1; then echo qmllint6; else echo qmllint; fi)

.PHONY: install dev update test lint preview uninstall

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

uninstall:
	./uninstall.sh
