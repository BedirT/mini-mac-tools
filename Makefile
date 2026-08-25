.PHONY: doctor lint test build verify package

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

package:
	@scripts/package.sh
