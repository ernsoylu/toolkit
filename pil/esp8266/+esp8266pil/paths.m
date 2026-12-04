function p = paths()
%PATHS Locations used by the ESP8266 PIL target (one place to change them).
here = fileparts(fileparts(mfilename('fullpath')));                  % pil/esp8266
root = fileparts(fileparts(here));                                    % project root
p.Here = here;
p.Build = fullfile(root, 'work', 'pil_esp8266');                      % SDK build of rtio_echo
p.Sdk = getenv('ESP8266_RTOS_SDK_PATH');                              % not IDF_PATH: may be an ESP32 IDF
if isempty(p.Sdk), p.Sdk = fullfile(getenv('HOME'), 'esp', 'ESP8266_RTOS_SDK'); end
p.GccBin = getenv('ESP8266_GCC_BIN');
if isempty(p.GccBin), p.GccBin = fullfile(getenv('HOME'), 'esp', 'xtensa-lx106-elf', 'bin'); end
p.Python = fullfile(root, 'work', 'esp8266_py', 'bin', 'python');     % venv with the SDK requirements
p.Esptool = fullfile(p.Sdk, 'components', 'esptool_py', 'esptool', 'esptool.py');
p.Toolchain = 'ESP8266 GCC (RTOS SDK) | gmake (64-bit Linux)';
p.Device = 'Generic->32-bit Embedded Processor';                      % lx106: 32-bit int/long/pointer, little endian
p.Port = getenv('ESP8266_PIL_PORT');                                  % empty: found by USB id (findBoard)
p.Baud = 230400;                                                      % = PIL_BAUD in rtiostream_esp8266.c; libmwrtiostreamserial rejects > 230400
p.FlashArgs = '--flash_mode dio --flash_freq 40m --flash_size 4MB';
end
