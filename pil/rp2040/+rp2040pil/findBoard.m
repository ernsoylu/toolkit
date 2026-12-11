function b = findBoard()
%FINDBOARD Where the RP2040 is: struct with Port, UsbId, Name, State ('app', 'micropython',
% 'bootsel' or 'none'). Found by USB vendor id 2e8a (pil/rp2040/flash_uf2.sh --find).
%   rp2040pil.findBoard()          % prints, e.g. "RP2040 on /dev/ttyACM0 (2e8a:000a Pico): app"
[st, out] = system(sprintf('env -u LD_LIBRARY_PATH "%s" --find 2>&1', rp2040pil.paths().Flash));
w = strsplit(strtok(strtrim(out), newline));                         % first board
b = struct('Port', '', 'UsbId', '', 'Name', '', 'State', 'none');
if st ~= 0
elseif strcmp(w{1}, 'bootsel')
    b.Port = w{2}; b.State = 'bootsel';                               % block device of the RPI-RP2 drive
else
    b.Port = w{1}; b.UsbId = ['2e8a:' w{2}]; b.Name = strjoin(w(3:end), ' ');
    b.State = 'app'; if strcmp(w{2}, '0005'), b.State = 'micropython'; end
end
if nargout == 0
    if st ~= 0, fprintf('%s\n', strtrim(out));
    elseif strcmp(b.State, 'bootsel'), fprintf('RP2040 in the USB bootloader (drive %s)\n', b.Port);
    else, fprintf('RP2040 on %s (%s %s): %s\n', b.Port, b.UsbId, b.Name, b.State); end
    clear b
end
end
