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
home = fullfile(getenv('HOME'), 'pico');
p.Sdk = env('PICO_SDK_PATH', fullfile(home, 'pico-sdk'));
p.FreeRTOS = env('FREERTOS_KERNEL_PATH', fullfile(home, 'FreeRTOS-Kernel'));  % manager firmware only (PIL is bare metal)
p.PicotoolCache = env('PICOTOOL_FETCH_FROM_GIT_PATH', fullfile(home, 'picotool-cache'));  % one picotool for every firmware build
end

function v = env(name, default)
v = getenv(name);
if isempty(v), v = default; end
end
