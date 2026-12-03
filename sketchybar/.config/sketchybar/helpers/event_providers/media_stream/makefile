# Clear SDK settings a launched bar can inherit after an OS upgrade.
bin/media_stream: main.swift media_state.swift | bin
	env -u SDKROOT -u MACOSX_DEPLOYMENT_TARGET /usr/bin/xcrun --sdk macosx swiftc -O main.swift media_state.swift -o $@

bin:
	mkdir bin
