#!/bin/bash
# Script to upload symbols to BugSplat for Linux

# Command line arguments
database="$1"
appName="$2"
version="$3"
symbolsDir="$4"
clientId="$5"
clientSecret="$6"

# The BugSplat CLI release to download. To move to a newer release, change the version and
# both checksums; each is in the .sha256 file beside its archive on the release page.
cliVersion="0.2.0"
case "$(uname -m)" in
    x86_64)
        cliTarget="x86_64-unknown-linux-musl"
        cliSha256="REPLACE_WITH_V0.2.0_SHA256"
        ;;
    aarch64 | arm64)
        cliTarget="aarch64-unknown-linux-musl"
        cliSha256="REPLACE_WITH_V0.2.0_SHA256"
        ;;
    *)
        echo "Error: the BugSplat CLI has no build for $(uname -m)"
        exit 1
        ;;
esac

# Set up paths
rootPath="$(cd "$(dirname "$0")/.." && pwd)"
toolsDir="${rootPath}/tools/linux"
cliDir="${toolsDir}/bugsplat-cli-${cliVersion}-${cliTarget}"
cli="${cliDir}/bugsplat"

# Download the BugSplat CLI if this version isn't there yet
if [ ! -x "${cli}" ]; then
    if [[ "${cliSha256}" == REPLACE_WITH_* ]]; then
        echo "Error: the BugSplat CLI checksum in $0 is a placeholder. Set it to the SHA-256 of bugsplat-cli-${cliTarget}.tar.gz from v${cliVersion}."
        exit 1
    fi

    archive="bugsplat-cli-${cliTarget}.tar.gz"
    tempDir="$(mktemp -d)"
    trap 'rm -rf "${tempDir}"' EXIT

    echo "Downloading BugSplat CLI v${cliVersion}..."
    if ! curl -fsSL "https://github.com/BugSplat-Git/bugsplat-cli/releases/download/v${cliVersion}/${archive}" -o "${tempDir}/${archive}"; then
        echo "Error: Failed to download ${archive}"
        exit 1
    fi

    actual="$(sha256sum "${tempDir}/${archive}" | cut -d ' ' -f 1)"
    if [ "${actual}" != "${cliSha256}" ]; then
        echo "Error: Checksum mismatch for ${archive}: expected ${cliSha256}, got ${actual}"
        exit 1
    fi

    tar -xzf "${tempDir}/${archive}" -C "${tempDir}"
    mkdir -p "${cliDir}"
    mv "${tempDir}/bugsplat-cli-${cliTarget}/bugsplat" "${cli}"
    chmod +x "${cli}"
    echo "Downloaded BugSplat CLI to ${cli}"
fi

# Upload symbols using glob pattern
echo "Uploading symbols from ${symbolsDir}"

# The CLI reads the credentials from the environment, which keeps them off its command line
BUGSPLAT_CLIENT_ID="${clientId}" BUGSPLAT_CLIENT_SECRET="${clientSecret}" \
    "${cli}" symbols upload -b "${database}" -a "${appName}" -v "${version}" -d "${symbolsDir}" -f "**/*.debug" -m
status=$?

if [ ${status} -ne 0 ]; then
    echo "Error: Symbol upload failed with exit code ${status}"
    exit ${status}
fi

echo "Symbol upload completed successfully"
