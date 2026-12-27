.PHONY: check test test-ui screenshots test-native verify

verify: check test test-ui

check:
	blood pkg fetch
	blood check
	blood lint

test:
	blood test

screenshots: test-ui

test-ui:
	./tests/ui/run.sh headless

test-native:
	./tests/ui/run.sh native
