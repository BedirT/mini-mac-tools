.PHONY: doctor lint test build verify harness

doctor:
	@scripts/doctor.sh

lint:
	@scripts/lint.sh

test:
	@scripts/test.sh

build:
	@scripts/build.sh

verify:
	@scripts/verify.sh

harness:
	@scripts/test-harness.sh

