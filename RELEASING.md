# Releasing

The Homebrew formula lives in [`Vesely/homebrew-tap`](https://github.com/Vesely/homebrew-tap), not in this repository, because its `sha256` only exists once a version is tagged.

1. Bump `version` in `Sources/keyboard-dim/main.swift`, commit, then tag and push:
   ```sh
   git tag v0.2.0 && git push origin main v0.2.0
   ```
2. Create the GitHub release from the tag (`gh release create v0.2.0 --generate-notes`).
3. Get the checksum of the source tarball:
   ```sh
   curl -sL https://github.com/Vesely/keyboard-dim/archive/refs/tags/v0.2.0.tar.gz | shasum -a 256
   ```
4. In `Vesely/homebrew-tap`, update `url` and `sha256` in `Formula/keyboard-dim.rb`, then run `brew audit --strict vesely/tap/keyboard-dim`.
5. Check it: `brew upgrade keyboard-dim && keyboard-dim --version`.

## First release only: create the tap

Create the public repository `Vesely/homebrew-tap` with this file as `Formula/keyboard-dim.rb`. Fill in `sha256` by running step 3 with `v0.1.0` in place of `v0.2.0`:

```ruby
class KeyboardDim < Formula
  desc "Turn off the keyboard backlight when screen brightness hits zero"
  homepage "https://github.com/Vesely/keyboard-dim"
  url "https://github.com/Vesely/keyboard-dim/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "<from step 3>"
  license "MIT"
  head "https://github.com/Vesely/keyboard-dim.git", branch: "main"

  depends_on macos: :ventura

  def install
    system "swift", "build", "--disable-sandbox", "-c", "release"
    system "strip", "-x", ".build/release/keyboard-dim"
    bin.install ".build/release/keyboard-dim"
  end

  service do
    run [opt_bin/"keyboard-dim", "run"]
    keep_alive crashed: true
    process_type :background
    log_path var/"log/keyboard-dim.log"
    error_log_path var/"log/keyboard-dim.log"
  end

  test do
    assert_match(/\A\d+\.\d+\.\d+\Z/, shell_output("#{bin}/keyboard-dim --version").strip)
  end
end
```
