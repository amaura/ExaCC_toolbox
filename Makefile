BASH ?= bash

.PHONY: test

test:
	$(BASH) tests/run.sh
