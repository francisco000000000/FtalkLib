# FtalkLib
[![Build and Release FtalkLib](https://github.com/francisco000000000/FtalkLib/actions/workflows/release.yml/badge.svg)](https://github.com/francisco000000000/FtalkLib/actions/workflows/release.yml)
<div align="center">
  <img width="256" src="https://github.com/user-attachments/assets/69f300e0-d98a-4544-8940-7db8ca767ff4" alt="Temporary Ftalk icon">
  <h3><sub>Temporary Ftalk ​​icon</sub></h3>
</div>

<div align="center">
  <h3>This repository contains only the build system for Ftalk's static libraries.</h3>
</div>

The generated `.tar.gz` archives provide precompiled static libraries (`.a`) and their corresponding headers (`.h`). They do not include the `ftalk_lib.so` shared library, as this library is expected to be built by the consuming application.

This allows other projects to use FtalkLib's libraries and headers without downloading or compiling the full source code of its dependencies.

Windows is not currently supported, as several dependencies require platform-specific build configurations and additional handling.
