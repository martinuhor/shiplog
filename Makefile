# ShipLog developer tasks. Run `make help` for the list.
#
# The toolchain is pinned to the gno release that the onyx-1 testnet runs, and
# is built into .tools/ so it does not touch any gno you have installed.

GNO_VERSION ?= v1.8.1
GNO_REPO    ?= https://github.com/gnolang/gno.git

TOOLS := $(CURDIR)/.tools
BIN   := $(TOOLS)/bin
REALMS := shiplog shipdemo

export PATH := $(BIN):$(PATH)

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show this list
	@awk 'BEGIN { FS = ":.*## " } /^[a-z.-]+:.*## / { printf "  %-10s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: tools
tools: $(BIN)/gno ## Build the pinned gno, gnokey and gnodev into .tools/bin (needs Go and git)

$(BIN)/gno:
	@command -v go >/dev/null || { echo "Go is required: https://go.dev/dl/"; exit 1; }
	@mkdir -p $(BIN)
	@test -d $(TOOLS)/gno/.git || git clone --depth 1 --branch $(GNO_VERSION) $(GNO_REPO) $(TOOLS)/gno
	cd $(TOOLS)/gno && GOBIN=$(BIN) $(MAKE) install.gno install.gnokey install.gnodev

.PHONY: test
test: tools ## Run the unit tests and the golden filetest of both realms
	@for r in $(REALMS); do echo "== $$r"; (cd realms/$$r && gno test .) || exit 1; done

.PHONY: lint
lint: tools ## Type-check and lint both realms
	@for r in $(REALMS); do echo "== $$r"; (cd realms/$$r && gno lint .) || exit 1; done

.PHONY: fmt
fmt: tools ## Format the realm sources in place
	gno fmt -w ./realms/shiplog ./realms/shipdemo

.PHONY: golden
golden: tools ## Rewrite the expected output of the filetest after an intended Render change
	cd realms/shiplog && gno test --update-golden-tests .

.PHONY: dev
dev: tools ## Run a local chain with both realms and gnoweb on http://127.0.0.1:8888
	cd realms && gnodev local -web-home /r/shiplog/shiplog $(DEV_ARGS)

.PHONY: deploy
deploy: tools ## Deploy to onyx-1: make deploy KEY=<gnokey key name>
	scripts/deploy.sh

.PHONY: demo
demo: tools ## Run the register, ship, review loop: make demo KEY=<key> REPO_URL=<url>
	scripts/demo.sh

.PHONY: clean
clean: ## Remove build/ (the pinned toolchain in .tools/ is kept)
	rm -rf build
