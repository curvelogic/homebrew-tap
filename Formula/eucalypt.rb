class Eucalypt < Formula
  desc "Tool for generating, templating and processing YAML, JSON, TOML"
  homepage "https://eucalypt.curvelogic.info/"
  version "0.16.1"

  on_macos do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.1/eucalypt-aarch64-osx.tgz"
      sha256 "177aa4e8e0416e9991443fd74b4236a0a77c76f764a14ed515d22d5e22522e22"
    end
  end

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.1/eucalypt-aarch64-linux.tgz"
      sha256 "3323030124c2afb1608d54c54a41c19d704b8b52be93e9b042789950698f4403"
    elsif Hardware::CPU.intel?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.1/eucalypt-x86_64-linux.tgz"
      sha256 "33c5d940c0d2820a70576325686f3954473ddd73d9c78694da2300784c4b6322"
    end
  end

  def install
    bin.install "eu"
  end

  test do
    assert_match "eu", shell_output("#{bin}/eu --version").strip
  end
end
