# Template: scripts/install-patched-borders.sh renders this into the local
# tap artifactcat/local, replacing @@PATCH_DIR@@.
#
# Upstream JankyBorders v1.9.0 (the felixkratz/formulae/borders release)
# plus borders/patches, against flicker on instant yabai Space switches
# (FelixKratz/JankyBorders#79): 0001 keeps borders of windows on hidden
# Spaces ordered in; 0002 keeps the focused border one sub-level above its
# window, so the window's raise and shadow do not dim it.
class Borders < Formula
  PATCH_DIR = "@@PATCH_DIR@@".freeze

  env :std
  desc "Window border system for macOS (Artifactcat patched build)"
  homepage "https://github.com/FelixKratz/JankyBorders"
  url "https://github.com/FelixKratz/JankyBorders/archive/refs/tags/v1.9.0.tar.gz"
  sha256 "70b5bff531b67a082cc0108d88a8355ba5e7c8326285533143c185efdf21769f"
  version "1.9.0-artifactcat.2"
  license "GPL-3.0-only"

  def install
    ENV.delete("CFLAGS")
    ENV.delete("LDFLAGS")
    ENV.delete("CXXFLAGS")

    patches = Dir["#{PATCH_DIR}/*.patch"].sort
    odie "No patches found in #{PATCH_DIR}" if patches.empty?
    patches.each { |patch| system "patch", "-p1", "-i", patch }

    (var/"log/jankyborders").mkpath
    system "make"
    system "codesign", "--force", "-s", "-", "#{buildpath}/bin/borders"
    bin.install "#{buildpath}/bin/borders"
    man1.install "#{buildpath}/docs/borders.1"

    (pkgshare/"patches").mkpath
    cp patches, pkgshare/"patches"
  end

  service do
    run opt_bin/"borders"
    environment_variables PATH: std_service_path_env, LANG: "en_US.UTF-8"
    keep_alive true
    process_type :interactive
    log_path var/"log/borders/borders.out.log"
    error_log_path var/"log/borders/borders.err.log"
  end

  test do
    assert_predicate bin/"borders", :executable?
  end
end
