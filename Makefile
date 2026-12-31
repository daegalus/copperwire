LUA ?= lua
FILES = CopperWire/CopperWire.toc CopperWire/Prices.lua CopperWire/History.lua CopperWire/Bridge.lua CopperWire/Icon.tga
ICON_SOURCE = artwork/CopperWire-master.png

.PHONY: test package icons

test:
	$(LUA) tests/test.lua
	$(LUA) tests/history.lua
	$(LUA) tests/detection.lua

package: test
	mkdir -p dist/CopperWire
	cp $(FILES) LICENSE NOTICE.md dist/CopperWire/
	cd dist && zip -q -X - $(FILES) CopperWire/LICENSE CopperWire/NOTICE.md > CopperWire.tmp.zip
	unzip -tq dist/CopperWire.tmp.zip
	mv dist/CopperWire.tmp.zip dist/CopperWire.zip

icons:
	ffmpeg -loglevel error -y -i $(ICON_SOURCE) -vf scale=512:512:flags=lanczos -frames:v 1 -update 1 artwork/CopperWire.png
	ffmpeg -loglevel error -y -i $(ICON_SOURCE) -vf scale=128:128:flags=lanczos -frames:v 1 -update 1 -pix_fmt bgra -rle 0 CopperWire/Icon.tga
