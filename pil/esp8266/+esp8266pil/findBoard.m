function b = findBoard()
%FINDBOARD Where the ESP8266 is: struct with Port, UsbId, Name ('' if none). The first /dev/ttyUSB*
% of a USB-serial bridge used on ESP8266 boards: CH340 (1a86), CP210x (10c4), FTDI (0403).
% ESP8266_PIL_PORT forces a port.
%   esp8266pil.findBoard()          % prints, e.g. "ESP8266 on /dev/ttyUSB0 (1a86:7523 USB Serial)"
b = struct('Port', esp8266pil.paths().Port, 'UsbId', '', 'Name', '');
ports = dir('/dev/ttyUSB*');
if isempty(b.Port), cand = strcat('/dev/', {ports.name}); else, cand = {b.Port}; end
for k = 1:numel(cand)
    [st, out] = system(sprintf('env -u LD_LIBRARY_PATH udevadm info -q property -n %s', cand{k}));
    if st ~= 0, continue; end
    prop = @(n) char(regexp(out, ['^' n '=(\S*)'], 'tokens', 'once', 'lineanchors'));
    vid = prop('ID_VENDOR_ID');
    if any(strcmp(vid, {'1a86', '10c4', '0403'})) || ~isempty(esp8266pil.paths().Port)
        b = struct('Port', cand{k}, 'UsbId', [vid ':' prop('ID_MODEL_ID')], 'Name', strrep(prop('ID_MODEL'), '_', ' '));
        break;
    end
end
if nargout == 0
    if isempty(b.UsbId), fprintf('no ESP8266 found (USB-serial bridge CH340 / CP210x / FTDI): check the cable\n');
    else, fprintf('ESP8266 on %s (%s %s)\n', b.Port, b.UsbId, b.Name); end
    clear b
end
end
