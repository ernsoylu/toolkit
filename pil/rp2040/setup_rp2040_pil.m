function setup_rp2040_pil(varargin)
%SETUP_RP2040_PIL Build the RP2040 PIL platform and register its toolchain + PIL target.
%   setup_rp2040_pil            % build into <project>/work/pil_rp2040 (skips the CMake build if the
%                               % SDK commit, compiler, MATLAB and platform sources are unchanged: pil_stamp)
%   setup_rp2040_pil('rebuild') % force the CMake build
% Needs: Pico SDK (PICO_SDK_PATH, default ~/pico/pico-sdk), arm-none-eabi-gcc (default the
% PlatformIO toolchain), cmake + make. Produces work/pil_rp2040/libpico_pil.a (Pico SDK runtime,
% USB stdio, TinyUSB, boot stage 2 and rtiostream_pico_usb.c), link flags taken from the SDK's
% own link line, and the toolchain 'RP2040 GCC (Pico SDK) | gmake (64-bit Linux)'. A model
% runs PIL on the board when it uses that toolchain (rtwTargetInfo.m in this folder).
here = fileparts(mfilename('fullpath'));
B = rp2040pil.paths();
sdk = getenv('PICO_SDK_PATH'); if isempty(sdk), sdk = fullfile(getenv('HOME'), 'pico', 'pico-sdk'); end
gccBin = B.GccBin;
assert(isfile(fullfile(sdk, 'pico_sdk_init.cmake')), 'Pico SDK not found at %s (set PICO_SDK_PATH)', sdk);
assert(isfile(fullfile(gccBin, 'arm-none-eabi-gcc')), 'arm-none-eabi-gcc not found in %s', gccBin);

stamp = pil_stamp(sdk, fullfile(gccBin, 'arm-none-eabi-gcc'), here); sf = fullfile(B.Build, 'pil_stamp.txt');
if ~isfile(fullfile(B.Build, 'rtio_echo.elf')) || ~isfile(sf) || ~strcmp(strtrim(fileread(sf)), stamp) || any(strcmp(varargin, 'rebuild'))
    cmd = sprintf(['cmake -S "%s" -B "%s" -G "Unix Makefiles" -DPICO_SDK_PATH="%s" ' ...
        '-DPICO_TOOLCHAIN_PATH="%s" -DPICO_BOARD=pico -DPICO_DEFAULT_BOOT_STAGE2=boot2_generic_03h ' ...
        '-DMATLAB_RTIOSTREAM_INCLUDE="%s" && make -C "%s" -j8'], here, B.Build, sdk, fileparts(gccBin), ...
        fullfile(matlabroot, 'toolbox', 'coder', 'rtiostream', 'src'), B.Build);
    [st, out] = system(cmd); assert(st == 0, 'Pico SDK build failed:\n%s', out);
    writelines(stamp, sf);                                           % SDK / compiler / sources of this build
end

% SDK link line of rtio_echo: everything but the program's own objects / output -> flags;
% all other objects (SDK, TinyUSB, rtiostream, boot stage 2) -> libpico_pil.a
lt = strtrim(fileread(fullfile(B.Build, 'CMakeFiles', 'rtio_echo.dir', 'link.txt')));
tok = regexp(lt, '"[^"]*"|\S+', 'match'); tok = strrep(tok, '"', '');
isObj = endsWith(tok, '.o'); objs = tok(isObj & ~contains(tok, 'rtio_echo.c.o'));
fl = tok(~isObj); fl = fl(2:end);                                    % drop the compiler command
k = find(strcmp(fl, '-o')); fl([k k+1]) = [];                        % -o rtio_echo.elf
fl = fl(~startsWith(fl, '-Wl,-Map=') & ~ismember(fl, {'-g', '-O3', '-DNDEBUG'}));   % keep -Wl,-L<build>: pico_flash_region.ld
lib = fullfile(B.Build, 'libpico_pil.a'); if isfile(lib), delete(lib); end
objs = fullfile(B.Build, objs);
[st, out] = system(sprintf('"%s" rcs "%s" %s', fullfile(gccBin, 'arm-none-eabi-ar'), lib, ...
    strjoin(strcat('"', objs, '"'), ' '))); assert(st == 0, 'ar failed:\n%s', out);
ldflags = [strjoin(fl, ' ') ' -Wl,--whole-archive "' lib '" -Wl,--no-whole-archive'];
cpu = '-mcpu=cortex-m0plus -mthumb';

% Toolchain: the host GNU gcc toolchain with the ARM cross compiler and RP2040 flags
tc = coder.make.getToolchainInfoFromRegistry('GNU gcc/g++ | gmake (64-bit Linux)');
tc.Name = rp2040pil.paths().Toolchain;
for t = {'C Compiler', 'arm-none-eabi-gcc'; 'C++ Compiler', 'arm-none-eabi-g++'; 'Linker', 'arm-none-eabi-gcc'; ...
         'C++ Linker', 'arm-none-eabi-g++'; 'Archiver', 'arm-none-eabi-ar'}'
    bt = tc.getBuildTool(t{1}); bt.setCommand(t{2}); bt.setPath(gccBin);
end
tc.getBuildTool('Linker').setFileExtension('Executable', '.elf');
tc.getBuildTool('C++ Linker').setFileExtension('Executable', '.elf');
for c = {'Debug', 'Faster Builds', 'Faster Runs'}
    bc = tc.getBuildConfiguration(c{1});
    o = '-O2'; if strcmp(c{1}, 'Debug'), o = '-O0 -g'; end
    % setValue keeps each option's macro (CFLAGS, LDFLAGS ...); a new BuildItem would drop it
    bc.getOption('C Compiler').setValue({['-c $(C_STANDARD_OPTS) ' cpu ' ' o ' -ffunction-sections -fdata-sections']});
    bc.getOption('C++ Compiler').setValue({['-c $(CPP_STANDARD_OPTS) ' cpu ' ' o ' -ffunction-sections -fdata-sections']});
    bc.getOption('Linker').setValue({ldflags});
    bc.getOption('C++ Linker').setValue({ldflags});
end
save(fullfile(B.Build, 'rp2040_gcc_toolchain.mat'), 'tc');
RTW.TargetRegistry.getInstance('reset');
fprintf('RP2040 PIL ready: %d objects in %s, toolchain "%s"\n', numel(objs), lib, tc.Name);
end
