# Third-Party Notices

zdepict is licensed under the [MIT License](LICENSE). Its binaries, and
every viewer page it writes (which carries the renderer as WebAssembly),
include code and data from the projects below.

## ztraj

- **Used for**: reading XTC, TRR, DCD and AMBER NetCDF trajectories (`ztraj-io`)
- **Source**: https://github.com/N283T/ztraj
- **License**: MIT

```
MIT License

Copyright (c) 2026 N283T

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
```

## xdrfile (through ztraj)

- **Used for**: the XTC and TRR readers in ztraj, integrated there from
  zxdrfile and derived from GROMACS libxdrfile with the mdtraj modifications
- **License**: BSD-2-Clause

```
BSD 2-Clause License:

BSD 2-Clause License

Copyright (c) 2009-2014, Erik Lindahl & David van der Spoel
Copyright (c) 2014, Robert T. McGibbon (mdtraj modifications)
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

## zchem

- **Used for**: molecules written as SMILES: reading them and giving them
  2D or 3D coordinates
- **Source**: https://github.com/N283T/zchem
- **License**: MIT, as ztraj above (Copyright (c) 2026 N283T)

## RDKit and others (through zchem)

What zdepict uses of zchem holds code and tables from RDKit
(https://github.com/rdkit/rdkit): the torsion preferences of ETKDGv3
(Copyright (C) 2017-2026 Sereina Riniker and other RDKit contributors), the
MMFF94 force field (Copyright (C) 2013-2021 Paolo Tosco and other RDKit
contributors; its parameter tables Copyright (c) Merck and Co., Inc., 1994,
1995, 1996, All Rights Reserved, as RDKit distributes them), the Universal
Force Field, the BFGS optimizer, the element data, and procedures written
after RDKit's. RDKit's licence:

```
BSD 3-Clause License

Copyright (c) 2006-2015, Rational Discovery LLC, Greg Landrum, and Julie Penzotti and others
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its
   contributors may be used to endorse or promote products derived from
   this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

zchem's mathematical functions are ports, through Zig, of musl's (MIT
License, Copyright (c) 2005-2020 Rich Felker, et al.), of Arm's
optimized-routines (MIT License, Copyright (c) 2018, Arm Limited), of Go's
math.Pow (BSD 3-Clause License as above, Copyright (c) 2009 The Go Authors;
the name not to be used is that of Google Inc.) and of FreeBSD's msun:
Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved. Developed
at SunPro, a Sun Microsystems, Inc. business. Permission to use, copy,
modify, and distribute this software is freely granted, provided that this
notice is preserved.

## TM-align

- **Used for**: `src/secondary.zig` assigns helices and strands from CA
  positions, for entries that record no secondary structure, by the method
  of TM-align's `make_sec` and with its distance tolerances. The code is
  written anew in Zig.
- **Source**: https://zhanggroup.org/TM-align/
- **Reference**: Y Zhang, J Skolnick. Nucl Acids Res 33, 2302-9 (2005)

```
TM-align: sequence-independent structure alignment of monomer proteins by
TM-score superposition. Please report issues to zhanglab@zhanggroup.org

References to cite:
Y Zhang, J Skolnick. Nucl Acids Res 33, 2302-9 (2005)

DISCLAIMER:
 Permission to use, copy, modify, and distribute the Software for any
 purpose, with or without fee, is hereby granted, provided that the
 notices on the head, the reference information, and this copyright
 notice appear in all copies or substantial portions of the Software.
 It is provided "as is" without express or implied warranty.
```

## Chemical Component Dictionary

- **Used for**: the double and triple bonds of the residues of a file that
  does not describe them (`src/dictionary.bin`, `src/dictionary_common.txt`,
  made by `scripts/ccd.py`)
- **Source**: https://www.wwpdb.org/data/ccd
- **License**: CC0 1.0 Universal, which asks for no notice; this one is here
  to say where the data are from

## Noto Sans and Noto Sans Mono

- **Used for**: the letters of labels, legends and scale bars in PNG
  pictures (`src/font_data.zig`: the outlines of 154 characters of Noto
  Sans at weight 500), and the characters of the `ascii` look in PNG
  pictures (`src/font_mono_data.zig`: the outlines of the 95 printable
  ASCII characters of Noto Sans Mono at weight 500), both written by
  `scripts/font.py`
- **Source**: https://github.com/notofonts/latin-greek-cyrillic (Noto Sans
  version 2.013, Noto Sans Mono version 2.014)
- **License**: SIL Open Font License 1.1

```
Copyright 2022 The Noto Project Authors (https://github.com/notofonts/latin-greek-cyrillic)

This Font Software is licensed under the SIL Open Font License, Version 1.1.
This license is copied below, and is also available with a FAQ at:
https://openfontlicense.org

-----------------------------------------------------------
SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007
-----------------------------------------------------------

PREAMBLE
The goals of the Open Font License (OFL) are to stimulate worldwide
development of collaborative font projects, to support the font creation
efforts of academic and linguistic communities, and to provide a free and
open framework in which fonts may be shared and improved in partnership
with others.

The OFL allows the licensed fonts to be used, studied, modified and
redistributed freely as long as they are not sold by themselves. The
fonts, including any derivative works, can be bundled, embedded,
redistributed and/or sold with any software provided that any reserved
names are not used by derivative works. The fonts and derivatives,
however, cannot be released under any other type of license. The
requirement for fonts to remain under this license does not apply
to any document created using the fonts or their derivatives.

DEFINITIONS
"Font Software" refers to the set of files released by the Copyright
Holder(s) under this license and clearly marked as such. This may
include source files, build scripts and documentation.

"Reserved Font Name" refers to any names specified as such after the
copyright statement(s).

"Original Version" refers to the collection of Font Software components as
distributed by the Copyright Holder(s).

"Modified Version" refers to any derivative made by adding to, deleting,
or substituting -- in part or in whole -- any of the components of the
Original Version, by changing formats or by porting the Font Software to a
new environment.

"Author" refers to any designer, engineer, programmer, technical
writer or other person who contributed to the Font Software.

PERMISSION & CONDITIONS
Permission is hereby granted, free of charge, to any person obtaining
a copy of the Font Software, to use, study, copy, merge, embed, modify,
redistribute, and sell modified and unmodified copies of the Font
Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components,
in Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled,
redistributed and/or sold with any software, provided that each copy
contains the above copyright notice and this license. These can be
included either as stand-alone text files, human-readable headers or
in the appropriate machine-readable metadata fields within text or
binary files as long as those fields can be easily viewed by the user.

3) No Modified Version of the Font Software may use the Reserved Font
Name(s) unless explicit written permission is granted by the corresponding
Copyright Holder. This restriction only applies to the primary font name as
presented to the users.

4) The name(s) of the Copyright Holder(s) and the Author(s) of the Font
Software shall not be used to promote, endorse or advertise any
Modified Version, except to acknowledge the contribution(s) of the
Copyright Holder(s) and the Author(s) or with their explicit written
permission.

5) The Font Software, modified or unmodified, in part or in whole,
must be distributed entirely under this license, and must not be
distributed under any other license. The requirement for fonts to
remain under this license does not apply to any document created
using the Font Software.

TERMINATION
This license becomes null and void if any of the above conditions are
not met.

DISCLAIMER
THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT
OF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT. IN NO EVENT SHALL THE
COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
INCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL
DAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM
OTHER DEALINGS IN THE FONT SOFTWARE.
```

## Zig standard library

- **Used for**: the binaries and the WebAssembly renderer are built with Zig
  and contain parts of its standard library (gzip and zstd decompression
  among them)
- **Source**: https://codeberg.org/ziglang/zig
- **License**: MIT

```
The MIT License (Expat)

Copyright (c) Zig contributors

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
```

## Not included

MP4 and WebM files from the command line are encoded by an `ffmpeg` that is
found on the machine, and an MP4 from the viewer by the browser's own
encoder. zdepict contains no video codec.
