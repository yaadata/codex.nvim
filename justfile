set shell := ["bash", "-cu"]

plenary_dir := ".deps/plenary.nvim"
panvimdoc_dir := ".deps/panvimdoc"
test_init := "tests/minimal_init.lua"

bootstrap-test-deps:
	mkdir -p .deps
	if [ -d "{{plenary_dir}}/.git" ]; then git -C "{{plenary_dir}}" pull --ff-only; else git clone --depth 1 https://github.com/nvim-lua/plenary.nvim "{{plenary_dir}}"; fi

bootstrap-panvimdoc:
	mkdir -p .deps
	if [ -d "{{panvimdoc_dir}}/.git" ]; then git -C "{{panvimdoc_dir}}" pull --ff-only; else git clone --depth 1 https://github.com/kdheepak/panvimdoc.git "{{panvimdoc_dir}}"; fi

test: bootstrap-test-deps test-unit test-contract

test-one file filter:
  HARNESS_TEST_FILE="{{file}}" HARNESS_TEST_FILTER="{{filter}}" HARNESS_PLENARY_PATH="{{plenary_dir}}" nvim --headless -u "{{test_init}}" -c 'lua require("plenary.busted").run("tests/test_filter.lua")' -c 'qa'

test-unit jobs="4":
	find tests/unit -name '*_spec.lua' -print0 | \
	xargs -0 -n1 -P "{{jobs}}" bash -cu \
	'HARNESS_PLENARY_PATH="{{plenary_dir}}" nvim --headless -u "{{test_init}}" -c "PlenaryBustedFile $1" -c "qa"' _

test-contract:
	HARNESS_PLENARY_PATH="{{plenary_dir}}" nvim --headless -u "{{test_init}}" -c 'PlenaryBustedFile tests/contract/provider_contract_spec.lua' -c 'qa'

test-file file:
	HARNESS_TEST_FILE={{file}} HARNESS_PLENARY_PATH="{{plenary_dir}}" nvim --headless -u "{{test_init}}" -c 'lua require("plenary.busted").run(vim.env.HARNESS_TEST_FILE)' -c 'qa'

helptags:
	nvim --headless -u NONE -i NONE -c 'helptags doc' -c 'qa'

vimdoc: bootstrap-panvimdoc
	bash "{{panvimdoc_dir}}/panvimdoc.sh" \
		--project-name harness.nvim \
		--input-file README.md \
		--vim-version "NVIM v0.12.0" \
		--treesitter true \
		--toc true \
		--demojify true
	just helptags

fmt:
	stylua lua plugin tests
	mdformat --number doc/ README.md

fmt-check:
	stylua --check lua plugin tests
	mdformat --number --check doc/ README.md

lint:
	if [ -f selene.toml ]; then selene --config selene.toml lua plugin tests; else selene lua plugin tests; fi

pre-commit-install:
	mise install aqua:pre-commit/pre-commit
	mise exec -- pre-commit install --hook-type pre-commit --hook-type commit-msg

pre-commit-run:
	mise exec -- pre-commit run --all-files
