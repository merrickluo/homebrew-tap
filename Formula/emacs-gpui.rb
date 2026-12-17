class EmacsGpui < Formula
  desc "GNU Emacs with an experimental GPUI (Rust) graphical frontend"
  homepage "https://github.com/merrickluo/emacs"
  url "https://github.com/merrickluo/emacs.git", branch: "feature/gpui"
  version "32.0.50"
  license "GPL-3.0-or-later"
  head "https://github.com/merrickluo/emacs.git", branch: "feature/gpui"

  depends_on :macos
  conflicts_with "emacs", because: "both install 'emacs' binaries"

  option "without-native-comp", "Build without native compilation"

  depends_on "autoconf" => :build
  depends_on "automake" => :build
  depends_on "pkgconf" => :build
  depends_on "rust" => :build
  depends_on "texinfo" => :build

  depends_on "giflib"
  depends_on "gmp"
  depends_on "gnutls"
  depends_on "harfbuzz"
  depends_on "jpeg-turbo"
  depends_on "libpng"
  depends_on "librsvg"
  depends_on "libtiff"
  depends_on "sqlite"
  depends_on "tree-sitter"
  depends_on "webp"

  if build.with? "native-comp"
    depends_on "gcc"
    depends_on "libgccjit"
  end

  uses_from_macos "libxml2"
  uses_from_macos "ncurses"
  uses_from_macos "zlib"

  def install
    args = %W[
      --disable-silent-rules
      --enable-locallisppath=#{HOMEBREW_PREFIX}/share/emacs/site-lisp
      --infodir=#{info}/emacs
      --prefix=#{prefix}
      --with-gpui
      --without-ns
      --without-x
      --with-gnutls
      --with-modules
      --with-rsvg
      --with-png
      --with-jpeg
      --with-gif
      --with-tiff
      --with-webp
      --with-sqlite3
      --with-tree-sitter
      --with-xml2
    ]

    if build.with? "native-comp"
      gcc_ver_major = (Formula["gcc"].any_installed_version || Formula["gcc"].version).major
      gcc_lib = Formula["gcc"].opt_lib/"gcc/#{gcc_ver_major}"
      libgccjit_lib = Formula["libgccjit"].opt_lib/"gcc/#{gcc_ver_major}"

      ENV.append "CFLAGS", "-I#{Formula["gcc"].opt_include}"
      ENV.append "CFLAGS", "-I#{Formula["libgccjit"].opt_include}"
      ENV.append "LDFLAGS", "-L#{gcc_lib}"
      ENV.append "LDFLAGS", "-L#{libgccjit_lib}"
      ENV.append_path "LIBRARY_PATH", gcc_lib
      ENV.append_path "LIBRARY_PATH", libgccjit_lib
      ENV.append_path "LIBRARY_PATH", "#{MacOS.sdk_path}/usr/lib"

      args << "--with-native-compilation=aot"
    else
      args << "--without-native-compilation"
    end

    system "./autogen.sh"
    system "./configure", *args
    system "make", "-j#{ENV.make_jobs}"
    system "make", "install"

    emacs_bin = (bin/"emacs").realpath
    rpaths = Utils.safe_popen_read("otool", "-l", emacs_bin)
                  .scan(/cmd LC_RPATH\n\s+cmdsize \d+\n\s+path (\S+)/)
                  .flatten
    rpaths.each do |rp|
      if rp.start_with?(buildpath.to_s, "@loader_path/../rust/")
        system "install_name_tool", "-delete_rpath", rp, emacs_bin
      end
    end
    system "codesign", "-s", "-", "-f", emacs_bin if Hardware::CPU.arm?
  end

  test do
    assert_equal "4", shell_output("#{bin}/emacs --batch --eval='(princ (+ 2 2))'").strip
    assert_equal "t", shell_output("#{bin}/emacs --batch --eval='(princ (featurep (quote gpui)))'").strip
  end
end
