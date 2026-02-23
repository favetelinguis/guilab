odin   := env_var_or_default("ODIN", "odin")
outdir := "build"

default: run

# Download JetBrains Mono font (run once before building)
setup:
    mkdir -p assets {{outdir}}
    curl -fL "https://github.com/JetBrains/JetBrainsMono/raw/master/fonts/ttf/JetBrainsMono-Regular.ttf" \
        -o assets/JetBrainsMono-Regular.ttf
    @echo "Font ready."

# Build for current (host) platform
build:
    mkdir -p {{outdir}}
    {{odin}} build . -out:{{outdir}}/dashboard -o:speed

# Build and run
run: build
    {{outdir}}/dashboard

# Cross-compile targets (static libs are bundled in vendor:raylib)
build-linux:
    mkdir -p {{outdir}}
    {{odin}} build . -target:linux_amd64   -out:{{outdir}}/dashboard-linux   -o:speed

build-mac-amd64:
    mkdir -p {{outdir}}
    {{odin}} build . -target:darwin_amd64  -out:{{outdir}}/dashboard-macos-amd64 -o:speed

build-mac-arm64:
    mkdir -p {{outdir}}
    {{odin}} build . -target:darwin_arm64  -out:{{outdir}}/dashboard-macos-arm64 -o:speed

# Windows requires MinGW (x86_64-w64-mingw32-gcc) on the PATH when building from Linux/macOS
build-windows:
    mkdir -p {{outdir}}
    {{odin}} build . -target:windows_amd64 -out:{{outdir}}/dashboard-windows.exe \
        -subsystem:windows -o:speed

build-all: build-linux build-mac-amd64 build-mac-arm64 build-windows

clean:
    rm -rf {{outdir}}
