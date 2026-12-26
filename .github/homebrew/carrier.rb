class Carrier < Formula
  desc "Run Claude Code, Codex and Antigravity on your own machines, live or unattended"
  homepage "https://github.com/AshuLab/carrier"
  license "MIT"

  depends_on "gh"
  depends_on "git"

  on_macos do
    on_arm do
      url "@BASE@/carrier-server-@VERSION@-darwin-arm64.tar.gz"
      sha256 "@SHA256_DARWIN_ARM64@"
    end
    on_intel do
      url "@BASE@/carrier-server-@VERSION@-darwin-x64.tar.gz"
      sha256 "@SHA256_DARWIN_X64@"
    end
  end

  on_linux do
    on_arm do
      url "@BASE@/carrier-server-@VERSION@-linux-arm64.tar.gz"
      sha256 "@SHA256_LINUX_ARM64@"
    end
    on_intel do
      url "@BASE@/carrier-server-@VERSION@-linux-x64.tar.gz"
      sha256 "@SHA256_LINUX_X64@"
    end
  end

  def install
    # the executable loads sqlite.node from beside its real path, so both stay together in libexec
    libexec.install "bin/carrier", "bin/sqlite.node"
    bin.install_symlink libexec/"carrier"
  end

  def caveats
    <<~EOS
      If `carrier server install` ran your server at login with a version before 0.38.0,
      run `carrier server install` once: that job ran Node, which this formula no longer has.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/carrier --version")
  end
end
