SOURCES=$(shell python3 scripts/read-config.py --sources )
SHAPE_SOURCES=$(shell find sources/NamcheShape.glyphspackage sources/NamcheShape -type f 2>/dev/null) scripts/namche_shape.py scripts/build_namche_shape.py
FAMILY=$(shell python3 scripts/read-config.py --family )
OPEN_SANS_SOURCES=$(shell find sources/NamcheShadowSans-Upright sources/NamcheShadowSans-Italic -type f) scripts/build_sans_open.py
EQUAL_INK_SOURCES=$(shell find sources/equal-ink -type f) scripts/equal_ink_corners.py scripts/equal_ink_tangents.py scripts/lowercase_fillet_tangents.py scripts/build_sans_equal_ink.py scripts/fontmake_deterministic.py scripts/finalize_equal_ink.py scripts/write_glyphspackage.py scripts/round_inner_corners.py scripts/recover_sans_production_source.py scripts/refresh_sans_italic_outlines.py scripts/latin_core.py
PYTHON?=venv/bin/python
SHAPING_REPORTS=out/fontspector/NamcheShadowSansVF-fontspector-report.json out/fontspector/NamcheShadowSans-fontspector-report.json out/fontspector/NamcheShadowMonoVF-fontspector-report.json out/fontspector/NamcheShadowMono-fontspector-report.json
SHAPING_FONT_DIRS=fonts/NamcheShadowSans/variable fonts/NamcheShadowSans/ttf fonts/NamcheShadowMono/variable fonts/NamcheShadowMono/ttf

help:
	@echo "###"
	@echo "# Build targets for $(FAMILY)"
	@echo "###"
	@echo
	@echo "  make build:  Builds the fonts and places them in the fonts/ directory"
	@echo "  make build-sans: rebuild Sans statics and VFs from the compatible equal-ink sources"
	@echo "  make check-sans-equal-ink: verify every Sans binary against the full recipe"
	@echo "  make build-sans-variable: rebuild both byte-identical Sans VFs from open sources"
	@echo "  make build-sans-italic-variable: rebuild the byte-identical italic Sans VF from open sources"
	@echo "  make refresh-sans-shaping COMPILED_SANS_BUILD=/path: refresh layout without changing approved outlines"
	@echo "  make build-shape: regenerate the Namche Shape statics from the pixel grid source"
	@echo "  make subset-webfonts: generate Latin WOFF2 subsets from the full release webfonts"
	@echo "  make update-geist: refresh the vendored upstream Geist webfonts from sources/geist-upstream.json"
	@echo "  make test:   Tests the fonts with fontspector"
	@echo "  make proof:  Creates HTML proof documents in the proof/ directory"
	@echo "  make images: Regenerates the README banners in .docs/img/"
	@echo

build: build.stamp

venv: venv/touchfile

customize: venv
	. venv/bin/activate; python3 scripts/customize.py

build.stamp: venv sources/config-NamcheShadowSans.yaml \
	$(SHAPE_SOURCES) $(SOURCES) $(OPEN_SANS_SOURCES) $(EQUAL_INK_SOURCES) \
	$(wildcard sources/googlefonts/*) sources/build.sh scripts/build_googlefonts.py scripts/latin_core.py sources/charsets/GF_Latin_Core.nam sources/subsets/sans-supplement.txt OFL.txt
	$(MAKE) check-source-copies
	rm -rf fonts namche-fonts namche-fonts.zip
	$(MAKE) build-mono
	$(MAKE) build-shape
	$(MAKE) build-sans
	$(MAKE) check-sans-open
	# fonts/Geist is a committed byte-faithful copy of the upstream Vercel
	# binaries (scripts/vendor_geist.py); restore it after the clean build.
	git checkout -- fonts/Geist
	. venv/bin/activate; python3 scripts/rename_font_metadata.py --check fonts
	. venv/bin/activate; python3 scripts/check_sans_variable.py
	$(MAKE) copy-npm-fonts
	$(MAKE) create-release-zip
	$(MAKE) build-googlefonts
	touch build.stamp

# Family-scoped targets let pull-request CI compile only the source that changed.
# They intentionally stop before assembling cross-family npm/release artifacts.
build-mono: venv sources/config-NamcheShadowMono.yaml \
	sources/NamcheShadowMono.glyphspackage \
	sources/NamcheShadowMono-Italic.glyphspackage
	rm -rf fonts/NamcheShadowMono
	. venv/bin/activate; gftools builder sources/config-NamcheShadowMono.yaml
	. venv/bin/activate; python3 scripts/rename_font_metadata.py fonts/NamcheShadowMono
	$(PYTHON) scripts/latin_core.py fonts/NamcheShadowMono

# Namche Shape is generated from the pixel grid of its Glyphs source; the
# random choices are seeded, so this rebuild is reproducible byte-for-outline.
build-shape: venv $(SHAPE_SOURCES)
	rm -rf fonts/NamcheShape
	. venv/bin/activate; python3 scripts/build_namche_shape.py
	. venv/bin/activate; python3 scripts/rename_font_metadata.py --check fonts/NamcheShape

check-source-copies:
	# Mono remains outline-identical; the Namche Shape grid permits reviewed source additions.
	# The checker also permits only reviewed Mono anchor metadata.
	$(PYTHON) scripts/check_source_copies.py

check-sans-variable: venv
	. venv/bin/activate; python3 scripts/check_sans_variable.py

# The complete recipe is open and consumes pinned clean contours and text
# identity/layout fixtures. Generated sources must be reviewed and committed
# with a design change; the full build synchronizes both source representations.
.PHONY: build-sans check-sans-equal-ink
build-sans: venv $(EQUAL_INK_SOURCES)
	rm -rf out/equal-ink
	$(PYTHON) scripts/build_sans_equal_ink.py --output out/equal-ink --finalize --promote
	$(PYTHON) scripts/rename_font_metadata.py --check fonts/NamcheShadowSans

check-sans-equal-ink:
	rm -rf out/equal-ink-check
	$(PYTHON) scripts/build_sans_equal_ink.py --output out/equal-ink-check --check

build-sans-variable: venv
	$(PYTHON) scripts/build_sans_open.py
	$(PYTHON) scripts/build_sans_open.py --check
	$(MAKE) copy-npm-fonts

.PHONY: check-sans-open
check-sans-open:
	$(PYTHON) scripts/build_sans_open.py --check

build-sans-italic-variable: venv
	$(PYTHON) scripts/build_sans_open.py --source sources/NamcheShadowSans-Italic
	$(PYTHON) scripts/build_sans_open.py --source sources/NamcheShadowSans-Italic --check
	$(MAKE) copy-npm-fonts

.PHONY: build-googlefonts
build-googlefonts:
	PYTHON="$(PYTHON)" sources/build.sh --check

refresh-sans-shaping: venv
	test -n "$(COMPILED_SANS_BUILD)" || (echo "Set COMPILED_SANS_BUILD to a fresh gftools Sans output." && exit 1)
	. venv/bin/activate; python3 scripts/refresh_shaping_tables.py --compiled "$(COMPILED_SANS_BUILD)" --output fonts/NamcheShadowSans
	. venv/bin/activate; python3 scripts/rename_font_metadata.py fonts/NamcheShadowSans
	. venv/bin/activate; python3 scripts/rename_font_metadata.py --check fonts/NamcheShadowSans
	$(MAKE) copy-npm-fonts

subset-webfonts:
	$(PYTHON) scripts/subset_webfonts.py --root fonts --layout release

# fonts/Geist mirrors the npm package pinned in sources/geist-upstream.json.
# update-geist refreshes the committed copy after a version bump; check-geist
# re-downloads the pinned tarball and byte-compares the committed files.
update-geist:
	python3 scripts/vendor_geist.py
	$(MAKE) copy-npm-fonts

check-geist:
	python3 scripts/vendor_geist.py --check

copy-npm-fonts: subset-webfonts
	# Clear any pre-existing build artifacts
	rm -rf packages/next/dist/fonts
	# Copy over the relevant font files
	mkdir -p packages/next/dist/fonts/namche-shadow-sans packages/next/dist/fonts/namche-shadow-mono packages/next/dist/fonts/namche-shape packages/next/dist/fonts/geist
	cp fonts/NamcheShadowSans/ttf/*.ttf packages/next/dist/fonts/namche-shadow-sans/
	cp fonts/NamcheShadowSans/webfonts/*.woff2 packages/next/dist/fonts/namche-shadow-sans/
	cp fonts/NamcheShadowSans/variable/*.ttf packages/next/dist/fonts/namche-shadow-sans/
	cp fonts/NamcheShadowMono/ttf/*.ttf packages/next/dist/fonts/namche-shadow-mono/
	cp fonts/NamcheShadowMono/webfonts/*.woff2 packages/next/dist/fonts/namche-shadow-mono/
	cp fonts/NamcheShadowMono/variable/*.ttf packages/next/dist/fonts/namche-shadow-mono/
	cp fonts/NamcheShape/webfonts/*.woff2 packages/next/dist/fonts/namche-shape/
	# Vendored upstream Geist keeps its exact file names and metadata.
	cp fonts/Geist/webfonts/*.woff2 packages/next/dist/fonts/geist/
	cp fonts/Geist/LICENSE.txt packages/next/dist/fonts/geist/
	# Apparently there is a naming mismatch between the font files for npm distribution and the actual font files,
	# so we need to rename them to the correct names.
	cd packages/next/dist/fonts/namche-shadow-sans && \
		mv NamcheShadowSans-ExtraLight.ttf NamcheShadowSans-UltraLight.ttf && \
		mv NamcheShadowSans-ExtraLight.woff2 NamcheShadowSans-UltraLight.woff2 && \
		mv NamcheShadowSans-ExtraLightItalic.ttf NamcheShadowSans-UltraLightItalic.ttf && \
		mv NamcheShadowSans-ExtraLightItalic.woff2 NamcheShadowSans-UltraLightItalic.woff2 && \
		mv NamcheShadowSans-Black.ttf NamcheShadowSans-UltraBlack.ttf && \
		mv NamcheShadowSans-Black.woff2 NamcheShadowSans-UltraBlack.woff2 && \
		mv NamcheShadowSans-ExtraBold.ttf NamcheShadowSans-Black.ttf && \
		mv NamcheShadowSans-ExtraBold.woff2 NamcheShadowSans-Black.woff2 && \
		mv NamcheShadowSans-BlackItalic.ttf NamcheShadowSans-UltraBlackItalic.ttf && \
		mv NamcheShadowSans-BlackItalic.woff2 NamcheShadowSans-UltraBlackItalic.woff2 && \
		mv NamcheShadowSans-ExtraBoldItalic.ttf NamcheShadowSans-BlackItalic.ttf && \
		mv NamcheShadowSans-ExtraBoldItalic.woff2 NamcheShadowSans-BlackItalic.woff2 && \
		mv 'NamcheShadowSans[wght].ttf' NamcheShadowSans-Variable.ttf && \
		mv 'NamcheShadowSans[wght].woff2' NamcheShadowSans-Variable.woff2
	cd packages/next/dist/fonts/namche-shadow-mono && \
		mv NamcheShadowMono-ExtraLight.ttf NamcheShadowMono-UltraLight.ttf && \
		mv NamcheShadowMono-ExtraLight.woff2 NamcheShadowMono-UltraLight.woff2 && \
		mv NamcheShadowMono-ExtraBold.ttf NamcheShadowMono-UltraBlack.ttf && \
		mv NamcheShadowMono-ExtraBold.woff2 NamcheShadowMono-UltraBlack.woff2 && \
		mv 'NamcheShadowMono[wght].ttf' NamcheShadowMono-Variable.ttf && \
		mv 'NamcheShadowMono[wght].woff2' NamcheShadowMono-Variable.woff2
	$(PYTHON) scripts/subset_webfonts.py --root packages/next/dist/fonts --layout package
	$(PYTHON) scripts/rename_font_metadata.py --check packages/next/dist/fonts
	node scripts/build-webfont-css.mjs

create-release-zip: subset-webfonts
	mkdir -p namche-fonts/fonts
	cp -r fonts/* namche-fonts/fonts/
	node scripts/build-webfont-css.mjs --cdn --out namche-fonts/fonts
	node scripts/check-release-webfont-css.mjs --release namche-fonts/fonts
	cp documentation/DESCRIPTION.en_us.html namche-fonts/ || true
	cp documentation/article/ARTICLE.en_us.html namche-fonts/ || true
	cp OFL.txt namche-fonts/
	zip -r namche-fonts.zip namche-fonts
	rm -rf namche-fonts

venv/touchfile: requirements.txt
	test -d venv || python3 -m venv venv
	. venv/bin/activate; pip install -Ur requirements.txt
	touch venv/touchfile

test: build.stamp fontspector-release check-language-shaping check-namche-shape \
	check-mono-hmetrics check-sans-counters

test-scripts: venv subset-webfonts
	. venv/bin/activate; python3 scripts/run_tests.py

fontspector: build.stamp fontspector-release

fontspector-release:
	rm -rf out/fontspector out/badges
	$(MAKE) fontspector-sans fontspector-mono fontspector-shape

fontspector-prepare:
	which fontspector || (echo "fontspector not found. Please install it with 'cargo install fontspector'." && exit 1)
	mkdir -p out/fontspector out/badges

fontspector-sans: fontspector-prepare
	TOCHECK=$$(find fonts/NamcheShadowSans/variable -type f 2>/dev/null); mkdir -p out/ out/fontspector; fontspector --profile googlefonts -l warn --full-lists --succinct --json out/fontspector/NamcheShadowSansVF-fontspector-report.json --badges out/badges $$TOCHECK  || echo '::warning file=sources/config-NamcheShadowSans.yaml,title=fontspector failures::The Sans variable-font QA check reported errors. Please check the generated report.'
	TOCHECK=$$(find fonts/NamcheShadowSans/ttf -type f 2>/dev/null); mkdir -p out/ out/fontspector; fontspector --profile googlefonts -l warn --full-lists --succinct --json out/fontspector/NamcheShadowSans-fontspector-report.json --badges out/badges $$TOCHECK  || echo '::warning file=sources/config-NamcheShadowSans.yaml,title=fontspector failures::The fontspector QA check reported errors in your font. Please check the generated report.'

fontspector-mono: fontspector-prepare
	TOCHECK=$$(find fonts/NamcheShadowMono/variable -type f 2>/dev/null); mkdir -p out/ out/fontspector; fontspector --profile googlefonts -l warn --full-lists --succinct --json out/fontspector/NamcheShadowMonoVF-fontspector-report.json --badges out/badges $$TOCHECK  || echo '::warning file=sources/config-NamcheShadowMono.yaml,title=fontspector failures::The fontspector QA check reported errors in your font. Please check the generated report.'
	TOCHECK=$$(find fonts/NamcheShadowMono/ttf -type f 2>/dev/null); mkdir -p out/ out/fontspector; fontspector --profile googlefonts -l warn --full-lists --succinct --json out/fontspector/NamcheShadowMono-fontspector-report.json --badges out/badges $$TOCHECK  || echo '::warning file=sources/config-NamcheShadowMono.yaml,title=fontspector failures::The fontspector QA check reported errors in your font. Please check the generated report.'

fontspector-shape: fontspector-prepare
	TOCHECK=$$(find fonts/NamcheShape/ttf -type f 2>/dev/null); mkdir -p out/ out/fontspector; fontspector --profile googlefonts -l warn --full-lists --succinct --json out/fontspector/NamcheShape-fontspector-report.json --badges out/badges $$TOCHECK  || echo '::warning file=scripts/namche_shape.py,title=fontspector failures::The fontspector QA check reported errors in your font. Please check the generated report.'

check-language-shaping:
	python3 scripts/check_language_shaping.py $(foreach dir,$(SHAPING_FONT_DIRS),--font-dir $(dir)) $(SHAPING_REPORTS)

check-language-shaping-sans:
	python3 scripts/check_language_shaping.py \
		--font-dir fonts/NamcheShadowSans/variable \
		--font-dir fonts/NamcheShadowSans/ttf \
		out/fontspector/NamcheShadowSansVF-fontspector-report.json \
		out/fontspector/NamcheShadowSans-fontspector-report.json

check-language-shaping-mono:
	python3 scripts/check_language_shaping.py \
		--font-dir fonts/NamcheShadowMono/variable \
		--font-dir fonts/NamcheShadowMono/ttf \
		out/fontspector/NamcheShadowMonoVF-fontspector-report.json \
		out/fontspector/NamcheShadowMono-fontspector-report.json

check-namche-shape: venv
	. venv/bin/activate; python3 scripts/check_namche_shape.py

check-namche-shape-reproducible: venv
	. venv/bin/activate; python3 scripts/check_namche_shape.py --reproducible --release-only

check-mono-hmetrics: venv
	. venv/bin/activate; python3 scripts/check_mono_hmetrics.py

check-sans-counters: venv
	. venv/bin/activate; python3 scripts/check_sans_counters.py

proof: venv build.stamp
	$(MAKE) proof-committed

# Proofs of the fonts/ tree as it is, without building it first.
.PHONY: proof-committed
proof-committed: venv
	TOCHECK=$$(find fonts/NamcheShadowSans/variable -type f 2>/dev/null); if [ -z "$$TOCHECK" ]; then TOCHECK=$$(find fonts/NamcheShadowSans/ttf -type f 2>/dev/null); fi ; . venv/bin/activate; mkdir -p out/ out/proof; diffenator2 proof $$TOCHECK -o out/proof

images: venv build.stamp
	. venv/bin/activate; python3 scripts/render_banners.py
	. venv/bin/activate; python3 scripts/render_shape_banner.py

%.png: %.py build.stamp
	. venv/bin/activate; python3 $< --output $@

clean:
	rm -rf venv
	find . -name "*.pyc" -delete

update-project-template:
	npx update-template https://github.com/googlefonts/googlefonts-project-template/

update: venv
	venv/bin/pip install --upgrade pip-tools
	# See https://pip-tools.readthedocs.io/en/latest/#a-note-on-resolvers for
	# the `--resolver` flag below.
	venv/bin/pip-compile --upgrade --verbose --resolver=backtracking requirements.in
	venv/bin/pip-sync requirements.txt

	git commit -m "Update requirements" requirements.txt
	git push
