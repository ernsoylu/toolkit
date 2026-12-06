function setup_esp8266_pil(varargin)
%SETUP_ESP8266_PIL Build the ESP8266 PIL platform and register its toolchain + PIL target.
%   setup_esp8266_pil            % build into <project>/work/pil_esp8266 (skips the SDK build if the
%                                % SDK commit, compiler, MATLAB and platform sources are unchanged: pil_stamp)
%   setup_esp8266_pil('rebuild') % force the SDK build
% Needs: ESP8266_RTOS_SDK v3.4 (ESP8266_RTOS_SDK_PATH, default ~/esp/ESP8266_RTOS_SDK), its
% xtensa-lx106-elf GCC 8.4 (ESP8266_GCC_BIN, default ~/esp/xtensa-lx106-elf/bin), cmake + make and
% uv (creates work/esp8266_py: Python 3.12 with the SDK requirements). Builds rtio_echo with the
% SDK (idf.py) and takes its link line for the PIL application: every SDK library except main
% (rtio_echo.c; the PIL main replaces it), linker scripts and -u options. A model runs PIL on the
% board when it uses the toolchain 'ESP8266 GCC (RTOS SDK) | gmake (64-bit Linux)'.
p = esp8266pil.paths();
assert(isfile(fullfile(p.Sdk, 'tools', 'idf.py')), 'ESP8266_RTOS_SDK not found at %s (set ESP8266_RTOS_SDK_PATH)', p.Sdk);
assert(isfile(fullfile(p.GccBin, 'xtensa-lx106-elf-gcc')), 'xtensa-lx106-elf-gcc not found in %s (set ESP8266_GCC_BIN)', p.GccBin);
sh = @(cmd) system(['unset LD_LIBRARY_PATH; PATH="$HOME/.local/bin:$PATH"; ' cmd]);   % MATLAB's libraries break Python / cmake; uv

if ~isfile(p.Python)                                                 % Python 3.12 venv with the SDK requirements
    venv = fileparts(fileparts(p.Python));
    [st, out] = sh(sprintf(['uv venv -q --python 3.12 "%s" && uv pip install -q --python "%s" ' ...
        '-r "%s" "setuptools<81" pip'], venv, p.Python, fullfile(p.Sdk, 'requirements.txt')));
    assert(st == 0, 'Python environment for the SDK failed (needs uv):\n%s', out);
end

stamp = pil_stamp(p.Sdk, fullfile(p.GccBin, 'xtensa-lx106-elf-gcc'), p.Here); sf = fullfile(p.Build, 'pil_stamp.txt');
if ~isfile(fullfile(p.Build, 'rtio_echo.elf')) || ~isfile(sf) || ~strcmp(strtrim(fileread(sf)), stamp) || any(strcmp(varargin, 'rebuild'))
    if ~isfolder(p.Build), mkdir(p.Build); end
    cfg = fullfile(p.Build, 'sdkconfig');
    if ~isfile(cfg), fclose(fopen(cfg, 'w')); end                    % the SDK wants it to exist; filled from sdkconfig.defaults
    cmd = sprintf(['cd "%s" && IDF_PATH="%s" MATLAB_RTIOSTREAM_INCLUDE="%s" PATH="%s:%s:$PATH" PYTHONWARNINGS=ignore ' ...
        '"%s" "%s/tools/idf.py" -G "Unix Makefiles" -B "%s" -DSDKCONFIG="%s" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 build'], ...
        p.Here, p.Sdk, fullfile(matlabroot, 'toolbox', 'coder', 'rtiostream', 'src'), p.GccBin, ...
        fileparts(p.Python), p.Python, p.Sdk, p.Build, cfg);           % CMake 4: mbedtls asks for CMake < 3.5
    [st, out] = sh(cmd); assert(st == 0, 'ESP8266_RTOS_SDK build failed:\n%s', out);
    writelines(stamp, sf);                                           % SDK / compiler / sources of this build
end

% SDK link line of rtio_echo: flags before the objects -> LDFLAGS; libraries, scripts and -u
% options after them -> the Linker's Libraries (TOOLCHAIN_LIBS, after the PIL objects; a
% TOOLCHAIN_LIBS macro would be overwritten by the template's empty one)
lt = strtrim(fileread(fullfile(p.Build, 'CMakeFiles', 'rtio_echo.elf.dir', 'link.txt')));
tok = regexp(lt, '"[^"]*"|\S+', 'match'); tok = strrep(tok, '"', '');
k = find(endsWith(tok, 'project_elf_src.c.obj'), 1);
ldflags = tok(2:k-1);                                                % drop the compiler command
libs = tok(k+3:end);                                                 % drop the stub object and "-o rtio_echo.elf"
libs = libs(~endsWith(libs, 'main/libmain.a') & ~startsWith(libs, {'-Wl,--cref', '-Wl,--Map='}));
rel = endsWith(libs, '.a') & ~startsWith(libs, '/');
libs(rel) = fullfile(p.Build, libs(rel));
cpu = '-mlongcalls -ffunction-sections -fdata-sections -fstrict-volatile-bitfields';

% Toolchain: the host GNU gcc toolchain with the Xtensa cross compiler and SDK flags
tc = coder.make.getToolchainInfoFromRegistry('GNU gcc/g++ | gmake (64-bit Linux)');
tc.Name = p.Toolchain;
for t = {'C Compiler', 'xtensa-lx106-elf-gcc'; 'C++ Compiler', 'xtensa-lx106-elf-g++'; 'Linker', 'xtensa-lx106-elf-g++'; ...
         'C++ Linker', 'xtensa-lx106-elf-g++'; 'Archiver', 'xtensa-lx106-elf-ar'}'
    bt = tc.getBuildTool(t{1}); bt.setCommand(t{2}); bt.setPath(p.GccBin);
end
tc.getBuildTool('Linker').setFileExtension('Executable', '.elf');
tc.getBuildTool('C++ Linker').setFileExtension('Executable', '.elf');
for c = {'Debug', 'Faster Builds', 'Faster Runs'}
    bc = tc.getBuildConfiguration(c{1});
    o = '-O2'; if strcmp(c{1}, 'Debug'), o = '-Og -g'; end
    % setValue keeps each option's macro (CFLAGS, LDFLAGS ...); a new BuildItem would drop it
    bc.getOption('C Compiler').setValue({['-c $(C_STANDARD_OPTS) ' cpu ' ' o]});
    bc.getOption('C++ Compiler').setValue({['-c $(CPP_STANDARD_OPTS) ' cpu ' ' o]});
    bc.getOption('Linker').setValue({strjoin(ldflags, ' ')});
    bc.getOption('C++ Linker').setValue({strjoin(ldflags, ' ')});
end
lk = tc.getBuildTool('Linker'); lk.Libraries = libs;                 % -> $(TOOLCHAIN_LIBS), after the objects
save(fullfile(p.Build, 'esp8266_gcc_toolchain.mat'), 'tc');
RTW.TargetRegistry.getInstance('reset');
fprintf('ESP8266 PIL ready: %d link items from %s, toolchain "%s"\n', numel(libs), p.Build, tc.Name);
end
