# macmon for Apple Silicon

Mac Power 1.6 packages the unmodified arm64 executable and [MIT license](LICENSE) from [vladkens/macmon v0.12.2](https://github.com/vladkens/macmon/releases/tag/v0.12.2). The [component reader](../../Sources/MacPower/Components.swift) decodes newline-delimited JSON from `macmon pipe`. The [build script](../../build.sh) copies both files into the app bundle.

| File | SHA-256 |
| --- | --- |
| macmon-v0.12.2-aarch64-apple-darwin.tar.gz | `e54ba1424a36f1128d7a2c7aa2ca156768bef456b920902b5b4fc7f8e82ab711` |
| macmon | `8cf0e3279505553e764fcb7f50c0aae15bfcd9866c8a63ac974081b99183bdf5` |

## Verify against the upstream release

From the repository root, download the upstream archive into a temporary directory and compare its contents with the vendored files.

```sh
(
  set -eu
  tmp=$(mktemp -d)
  trap 'rm -f "$tmp/macmon.tar.gz" && rmdir "$tmp"' EXIT
  curl -fL https://github.com/vladkens/macmon/releases/download/v0.12.2/macmon-v0.12.2-aarch64-apple-darwin.tar.gz -o "$tmp/macmon.tar.gz"
  echo "e54ba1424a36f1128d7a2c7aa2ca156768bef456b920902b5b4fc7f8e82ab711  $tmp/macmon.tar.gz" | shasum -a 256 -c -
  tar -xOf "$tmp/macmon.tar.gz" macmon | cmp - Vendor/macmon/macmon
  tar -xOf "$tmp/macmon.tar.gz" LICENSE | cmp - Vendor/macmon/LICENSE
)
```
