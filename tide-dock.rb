class TideDock < Formula
  desc "Customizable macOS Dock that shows memory usage per app"
  homepage "https://github.com/Sagargiri1707/mac-desktop"
  url "https://github.com/Sagargiri1707/mac-desktop.git",
      revision: "0cbe5b04cd0b3f23411c6efef5f864ccb87228ab"
  version "0.1.0"

  depends_on xcode: ["26.0", :build]
  depends_on arch: :arm64
  depends_on macos: :tahoe

  def install
    system "make", "app"
    prefix.install "build/Tide.app"
    (bin/"tide-dock").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_prefix}/Tide.app" "$@"
    SH
    chmod 0755, bin/"tide-dock"
  end

  def caveats
    <<~EOS
      Run tide-dock to launch Tide. Keep Apple's Dock enabled while testing.
      Quit Tide from its wave menu before upgrading or uninstalling.
    EOS
  end

  test do
    assert_path_exists prefix/"Tide.app/Contents/MacOS/TideWatchdog"
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", prefix/"Tide.app"
  end
end
