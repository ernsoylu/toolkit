function p = paths()
%PATHS Locations used by the RP2040 PIL target (one place to change them).
here = fileparts(fileparts(mfilename('fullpath')));                  % pil/rp2040
p.Here = here;
p.Build = fullfile(fileparts(fileparts(here)), 'work', 'pil_rp2040');  % <project>/work/pil_rp2040
p.GccBin = getenv('RP2040_GCC_BIN');
if isempty(p.GccBin), p.GccBin = fullfile(getenv('HOME'), '.platformio', 'packages', 'toolchain-gccarmnoneeabi', 'bin'); end
p.Toolchain = 'RP2040 GCC (Pico SDK) | gmake (64-bit Linux)';
p.Picotool = fullfile(p.Build, '_deps', 'picotool-build', 'picotool');
p.Flash = fullfile(here, 'flash_uf2.sh');
p.Port = getenv('RP2040_PIL_PORT');                                  % empty: found by USB id (flash_uf2.sh)
end
