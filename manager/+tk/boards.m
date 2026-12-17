function b = boards(name)
%BOARDS Board table (docs/manager_design.md section 6). boards() = all, boards(name) = one or empty.
%   Merged from manager/boards/<name>.json (which chip, which chip pins reach the user, on-board
%   parts) and manager/chips/<chip>.json (target, pin functions, clock, limits). The open project's
%   target/boards/<name>.json (custom PCBs, toolkit board new) are boards too, checked the same way.
%   gpio:       pins a plain interface may use (GP<n>)
%   resources:  on-board parts (name, pins, kinds, note): their pins are reserved, an interface
%               binds to one by name (io assign x onboard:<name>) if its kind is in kinds
%   adc:        ADC pins (chip ADC pins the board routes; RP2040 channel = pin - 26)
%   pads:       solder pads on the back (io list note)
%   ws2812:     pin of the firmware's status light ([] = none)
%   title:      name in Model Settings > Hardware board (tk.register_boards)
%   processor / denormals: the chip's code generation device (target.Processor) and denormal
%               behaviour, the same as its PIL configuration
%   pico_board: SDK board (flash size, board defines; 'none' = bare chip)
%   boot2:      SDK boot stage 2 ('' = the SDK board's own; 'boot2_generic_03h' when the flash
%               is unknown: slow reads, about twice the execution time, section 6)
%   flash_bytes: flash size for a board without an SDK board header ([] = the header's; the bare
%               chip says 2 MB, the SDK linker's default: set it to the PCB's flash chip)
%   clk_sys_hz: clk_sys the pin rules assume (SDK default; io_init checks it at boot)
%   vref_mv:    ADC reference default          adc_full: ADC full scale (counts)
%   pwmi_budget: edges/s of all PWMI together (2 x max_freq each; provisional, S5)
%   file:       the board's JSON file
% ponytail: clk_sys_hz is the SDK 2.x RP2040 default (125 MHz), not read from the pinned SDK's
% headers; the boot check in io_init catches a mismatch.
m = fileparts(fileparts(mfilename('fullpath')));
f = dir(fullfile(m, 'boards', '*.json'));
d = local_dir();
if ~isempty(d), f = [f; dir(fullfile(d, '*.json'))]; end
names = cellfun(@(x) x(1:end-5), {f.name}, 'UniformOutput', false);
[u, ~, j] = unique(names);
dup = u(accumarray(j(:), 1) > 1);
if ~isempty(dup)
    error('toolkit:invalid', 'board %s: target/boards/%s.json has the name of a toolkit board: rename it.', dup{1}, dup{1});
end
if nargin
    f = f(strcmp(names, char(name)));
end
b = struct('name', {}, 'title', {}, 'target', {}, 'processor', {}, 'denormals', {}, 'pico_board', {}, 'boot2', {}, 'gpio', {}, ...
    'resources', {}, 'flash_bytes', {}, 'adc', {}, 'pads', {}, 'ws2812', {}, 'clk_sys_hz', {}, 'vref_mv', {}, 'adc_full', {}, 'pwmi_budget', {}, 'file', {});
for k = 1:numel(f)
    b(k) = merge(m, f(k), ~startsWith(f(k).folder, m));
end
[t, ~, j] = unique({b.title});
dup = t(accumarray(j(:), 1) > 1);
if ~isempty(dup), error('toolkit:invalid', 'boards %s: same title "%s".', strjoin({b(strcmp({b.title}, dup{1})).name}, ' and '), dup{1}); end
end

function b = merge(m, f, local)
n = f.name(1:end-5);
file = fullfile(f.folder, f.name);
lbl = n;
if local, lbl = sprintf('%s (target/boards/%s)', n, f.name); end
bad = @(varargin) error('toolkit:invalid', ['board %s: ' varargin{1} '.'], lbl, varargin{2:end});
try
    s = jsondecode(fileread(file));
catch me
    bad('not valid JSON (%s)', me.message);
end
for r = {'title', 'chip', 'gpio'}
    if ~isfield(s, r{1}), bad('%s: missing', r{1}); end
end
if ~ischar(s.title) || isempty(s.title), bad('title: must be text'); end
cf = fullfile(m, 'chips', [char(string(s.chip)) '.json']);
if ~ischar(s.chip) || ~isfile(cf)
    c = dir(fullfile(m, 'chips', '*.json'));
    bad('chip: unknown chip "%s" (known: %s)', char(string(s.chip)), strjoin(cellfun(@(x) x(1:end-5), {c.name}, 'UniformOutput', false), ', '));
end
c = jsondecode(fileread(cf));
gpio = row(s.gpio);
cg = row(c.gpio);
x = setdiff(gpio, cg);
if ~isempty(x), bad('%s not a usable pin of chip %s', tk.pin_ranges(x), s.chip); end
res = struct('name', {}, 'pins', {}, 'kinds', {}, 'note', {});
taken = gpio;
kinds = {tk.kinds().name};
if isfield(s, 'resources') && isstruct(s.resources)
    for r = fieldnames(s.resources)'
        e = s.resources.(r{1});
        g = ['resources.' r{1}];
        if ~isstruct(e) || ~isfield(e, 'pins'), bad('%s.pins: missing', g); end
        q = row(e.pins);
        k = opt(e, 'kinds');
        if isempty(k), k = {}; end
        k = reshape(cellstr(k), 1, []);
        x = setdiff(q, cg);
        if ~isempty(x), bad('%s: %s not a usable pin of chip %s', g, tk.pin_ranges(x), s.chip); end
        x = intersect(q, taken);
        if ~isempty(x), bad('%s: %s already in gpio or another resource (a resource''s pins are its own)', g, tk.pin_ranges(x)); end
        x = setdiff(k, kinds);
        if ~isempty(x), bad('%s.kinds: unknown kind %s (known: %s)', g, x{1}, strjoin(kinds, ', ')); end
        % ponytail: an interface binds to a one-pin resource; multi-pin parts (OLED, SD) as bus devices (D0)
        if ~isempty(k) && numel(q) ~= 1, bad('%s: kinds need exactly one pin', g); end
        taken = [taken q]; %#ok<AGROW>
        res(end+1) = struct('name', r{1}, 'pins', q, 'kinds', {k}, 'note', char(opt(e, 'note'))); %#ok<AGROW>
    end
end
b = struct('name', n, 'title', s.title, 'target', c.target, 'processor', c.processor, ...
    'denormals', c.denormals, 'pico_board', char(opt(s, 'pico_board')), ...
    'boot2', char(opt(s, 'boot2')), 'gpio', gpio, 'resources', res, 'flash_bytes', opt(s, 'flash_bytes'), ...
    'adc', row(intersect(row(c.adc), gpio)), 'pads', row(opt(s, 'pads')), ...
    'ws2812', row(opt(s, 'ws2812')), 'clk_sys_hz', opt(c, 'clk_sys_hz'), 'vref_mv', opt(c, 'vref_mv'), ...
    'adc_full', opt(c, 'adc_full'), 'pwmi_budget', opt(c, 'pwmi_budget'), 'file', file);
end

function d = local_dir()
% target/boards of the open toolkit project ('' when none is open)
d = '';
try
    r = char(currentProject().RootFolder);
catch
    return
end
if isfile(fullfile(r, 'project.json')), d = fullfile(r, 'target', 'boards'); end
end

function v = opt(s, key)
v = [];
if isfield(s, key), v = s.(key); end
end

function x = row(x)
% jsondecode gives columns; the pin rules use rows, and [] for none
if isempty(x), x = []; else, x = reshape(double(x), 1, []); end
end
