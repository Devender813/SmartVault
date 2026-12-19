# SmartVault third-party notices

## Advanced Search and SmartVault Drop

[basic_utils 5.8.2](https://pub.dev/packages/basic_utils/versions/5.8.2) generates per-session keys and X.509 certificates. [Pointy Castle](https://pub.dev/packages/pointycastle/license) is a transitive dependency. Keep generated notices for the complete resolved dependency tree with distributions. Transfers use Dart TLS and the existing crypto package for SHA-256.

MIT License

Copyright (c) 2023 Ephenodrom

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## File Converter

No new third-party package or executable is bundled by Stage 8. Keep Flutter's generated package license inventory and the existing asset notices with distributions. Check the resolved dependency tree and native artifacts before release.

| Reused component | Terms and use |
|---|---|
| [image 4.13.1](https://pub.dev/packages/image/versions/4.13.1) | MIT, still-image decoding and encoding. License reproduced below. |
| [pdf](https://pub.dev/packages/pdf/license) | Apache-2.0, PDF composition |
| [pdfrx](https://pub.dev/packages/pdfrx/license) and [PDFium](https://pdfium.googlesource.com/pdfium/+/refs/heads/main/LICENSE) | MIT wrapper and BSD-style native engine. Retain the applicable PDFium dependency notices for the binaries produced by build hooks. |
| [archive](https://pub.dev/packages/archive/license) and [xml](https://pub.dev/packages/xml/license) | MIT, Office packages |
| [crypto](https://pub.dev/packages/crypto/license) | BSD-3-Clause, verification |
| Noto Sans | [SIL Open Font License 1.1](assets/studio/OFL.txt) |
| Android [MediaExtractor](https://developer.android.com/reference/android/media/MediaExtractor) and [MediaMuxer](https://developer.android.com/reference/android/media/MediaMuxer) | Device APIs, no separate codec binary shipped |

## Optional Windows installation

SmartVault can launch separately installed [FFmpeg](https://ffmpeg.org/ffmpeg.html) and [ffprobe](https://ffmpeg.org/ffprobe.html) as local processes. The app does not install, link or distribute these executables. Runtime checks cannot certify provenance, licensing or codec patent rights.

[FFmpeg licensing](https://ffmpeg.org/legal.html) varies by build. LGPL builds exist. Enabling GPL components such as libx264 changes applicable terms. Nonfree configurations may prohibit redistribution. Check the actual binaries, linked libraries and relevant codec rights before any distribution. The optional MP4 encoder path requires libx264. No binary distribution is proposed here. The [retired FFmpegKit project](https://github.com/arthenica/ffmpeg-kit) is not used.

## image license

The MIT License

Copyright (c) 2013-2022 Brendan Duncan.
All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
