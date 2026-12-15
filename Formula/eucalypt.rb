class Eucalypt < Formula
  desc "Tool for generating, templating and processing YAML, JSON, TOML"
  homepage "https://eucalypt.curvelogic.info/"
  version "0.16.3"

  on_macos do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.3/eucalypt-aarch64-osx.tgz"
      sha256 "8dce46993a4add177106b74f1cbc70947313ef7facfe1a1886869e13d7402c90"
    end
  end

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.3/eucalypt-aarch64-linux.tgz"
      sha256 "54618fccd97b1693b327559ae27533417022d63a6961596456fe3b6c038286e7"
    elsif Hardware::CPU.intel?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.3/eucalypt-x86_64-linux.tgz"
      sha256 "9288df328cc9978687330cb8fe83ae2a817b99d3cf75cfd33a7802f3c6606491"
    end
  end

  def install
    bin.install "eu"
  end

  test do
    assert_match "eu", shell_output("#{bin}/eu --version").strip
  end
end
