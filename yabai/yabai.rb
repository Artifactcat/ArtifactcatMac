# Homebrew formula for Artifactcat's patched yabai.
#
# Template: scripts/install-patched-yabai.sh copies it into the local tap
# artifactcat/local and replaces @@PATCH_DIR@@ with the tap's copy of
# yabai/patches. It builds a pinned upstream commit plus the macOS 27 patches,
# so the result only changes when this file or a patch changes.
class Yabai < Formula
  desc "Tiling window manager (upstream b96339d + Artifactcat macOS 27 patches)"
  homepage "https://github.com/asmvik/yabai"
  url "https://github.com/asmvik/yabai.git",
      revision: "b96339d1f8c2bbb45387154da830e96c987a116c"
  version "7.1.25-b96339d-artifactcat.1"
  license "MIT"

  depends_on :macos => :big_sur

  PATCH_DIR = "@@PATCH_DIR@@".freeze

  def install
    patches = Dir["#{PATCH_DIR}/*.patch"].sort
    odie "No yabai patches found in #{PATCH_DIR}" if patches.empty?
    patches.each { |patch_file| system "git", "apply", "--whitespace=nowarn", patch_file }

    man.mkpath
    system "make", "-j1", "install"
    system "codesign", "-fs", "-", "#{buildpath}/bin/yabai"

    bin.install "#{buildpath}/bin/yabai"
    (pkgshare/"examples").install "#{buildpath}/examples/yabairc"
    (pkgshare/"examples").install "#{buildpath}/examples/skhdrc"
    # Copy, not install: the patches live in the tap, which the build sandbox
    # may read but not move files out of.
    (pkgshare/"patches").mkpath
    cp patches, pkgshare/"patches"
    man1.install "#{buildpath}/doc/yabai.1"
  end

  def caveats
    <<~EOS
      Every rebuild is a new binary to macOS:
        - re-add yabai in System Settings > Privacy & Security >
          System & App Protection Override
        - rerun scripts/install-yabai-sudoers.sh
    EOS
  end

  test do
    assert_match "yabai-v7.1.25", shell_output("#{bin}/yabai --version")
  end
end
