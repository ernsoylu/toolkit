function b = boards(name)
%BOARDS Board table (next_steps.md section 6). boards() = all, boards(name) = one or empty.
b = struct('name',       {'pico',   'rp2040_zero',           'esp8266'}, ...
           'target',     {'rp2040', 'rp2040',                'esp8266'}, ...
           'pico_board', {'pico',   'waveshare_rp2040_zero', ''});
if nargin, b = b(strcmp({b.name}, char(name))); end
end
