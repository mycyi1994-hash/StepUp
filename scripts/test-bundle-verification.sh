#!/usr/bin/env bash
# Disposable fixtures only. No network, upload or release credentials.
set -euo pipefail
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir -p base/manifest
echo test > base/manifest/AndroidManifest.xml
echo test > BundleConfig.pb
jar cf sample.aab BundleConfig.pb base
export FIXTURE_PASS="$(openssl rand -hex 24)"
keytool -genkeypair -alias fixture -keyalg RSA -dname CN=Fixture -validity 1 -keystore fixture.jks -storepass:env FIXTURE_PASS >/dev/null
UPLOAD_CERT_SHA256=$(keytool -exportcert -alias fixture -keystore fixture.jks -storepass:env FIXTURE_PASS | sha256sum | cut -d' ' -f1)
export UPLOAD_CERT_SHA256
verify() { java "$root/tools/VerifyBundle.java" sample.aab; }
reject() { if verify 2>/dev/null; then echo "fixture unexpectedly accepted"; exit 1; fi; }
reject
jarsigner -keystore fixture.jks -storepass:env FIXTURE_PASS sample.aab fixture >/dev/null
verify
UPLOAD_CERT_SHA256=$(printf '%064d' 0) reject
echo unapproved > other
jar uf sample.aab other
reject
