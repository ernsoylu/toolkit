function b = boards(name)
%BOARDS Board table (docs/manager_design.md section 6). boards() = all, boards(name) = one or empty.
%   Merged from manager/boards/<name>.json (which chip, which chip pins reach the user, on-board
%   parts) and manager/chips/<chip>.json (target, pin functions, clock, limits).
%   gpio:       pins an interface may use        out_only: of those, output kinds only (LED)
%   adc:        ADC pins (chip ADC pins the board routes; RP2040 channel = pin - 26)
%   pads:       solder pads on the back (io list note)
%   ws2812:     pin of the firmware's status light ([] = none)
%   title:      name in Model Settings > Hardware board (tk.register_boards)
%   processor / denormals: the chip's code generation device (target.Processor) and denormal
%               behaviour, the same as its PIL configuration
%   pico_board: SDK board (flash size, board defines; 'none' = bare chip)
%   boot2:      SDK boot stage 2 ('' = the SDK board's own; 'boot2_generic_03h' when the flash
%               is unknown: slow reads, about twice the execution time, section 6)
%   clk_sys_hz: clk_sys the pin rules assume (SDK default; io_init checks it at boot)
%   vref_mv:    ADC reference default          adc_full: ADC full scale (counts)
%   pwmi_budget: edges/s of all PWMI together (2 x max_freq each; provisional, S5)
% ponytail: clk_sys_hz is the SDK 2.x RP2040 default (125 MHz), not read from the pinned SDK's
% headers; the boot check in io_init catches a mismatch.
m = fileparts(fileparts(mfilename('fullpath')));
f = dir(fullfile(m, 'boards', '*.json'));
if nargin
    f = f(strcmp({f.name}, [char(name) '.json']));
end
b = struct('name', {}, 'title', {}, 'target', {}, 'processor', {}, 'denormals', {}, 'pico_board', {}, 'boot2', {}, 'gpio', {}, 'out_only', {}, 'adc', {}, ...
    'pads', {}, 'ws2812', {}, 'clk_sys_hz', {}, 'vref_mv', {}, 'adc_full', {}, 'pwmi_budget', {});
for k = 1:numel(f)
    b(k) = merge(m, f(k));
end
end

function b = merge(m, f)
n = extractBefore(f.name, '.json');
s = read(fullfile(f.folder, f.name));
c = read(fullfile(m, 'chips', [s.chip '.json']));
gpio = row(s.gpio);
bad = setdiff(gpio, row(c.gpio));
if ~isempty(bad)
    error('toolkit:invalid', 'board %s: %s not a usable pin of chip %s', n, tk.pin_ranges(bad), s.chip);
end
b = struct('name', n, 'title', s.title, 'target', c.target, 'processor', c.processor, ...
    'denormals', c.denormals, 'pico_board', s.pico_board, ...
    'boot2', char(opt(s, 'boot2')), 'gpio', gpio, ...
    'out_only', row(s.out_only), 'adc', row(intersect(row(c.adc), gpio)), 'pads', row(s.pads), ...
    'ws2812', row(s.ws2812), 'clk_sys_hz', opt(c, 'clk_sys_hz'), 'vref_mv', opt(c, 'vref_mv'), ...
    'adc_full', opt(c, 'adc_full'), 'pwmi_budget', opt(c, 'pwmi_budget'));
end

function s = read(p)
s = jsondecode(fileread(p));
end

function v = opt(s, key)
v = [];
if isfield(s, key), v = s.(key); end
end

function x = row(x)
% jsondecode gives columns; the pin rules use rows, and [] for none
if isempty(x), x = []; else, x = reshape(double(x), 1, []); end
end
