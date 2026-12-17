function flash(varargin)
%FLASH toolkit flash [Port /dev/ttyACM0] [Force true] (docs/manager_design.md section 4 "Flash")
%   Refuses without a manifest or when the project changed since the last build (input hash;
%   Force true flashes the old image anyway). Exactly one RP2040 must be connected unless Port
%   (else RP2040_PIL_PORT) names it. After flashing, asks the firmware for its build id ('v').
[~, o] = tk.args(varargin, struct('Port', '', 'Force', false), 0);
[~, root, p] = tk.ctx();
tg = tk.boards(p.board).target;
if ~strcmp(tg, 'rp2040')
    error('toolkit:notImplemented', '%s target: not implemented yet, models and wrapper are ready.', upper(tg));
end
man = fullfile(root, 'work', 'fw', [p.name '.manifest.json']);
if ~isfile(man)
    error('toolkit:noBuild', 'No firmware build of %s (no work/fw/%s.manifest.json): run toolkit build.', p.name, p.name);
end
m = jsondecode(fileread(man));
uf2 = fullfile(root, m.uf2);
if ~isfile(uf2) || ~strcmp(tk.sha256(tk.read_bytes(uf2)), m.uf2_sha256)
    error('toolkit:noBuild', '%s is not the image of the last build: run toolkit build.', m.uf2);
end
[tools, loc] = tk.fw_tools(root);
if ~strcmp(tk.input_hash(root, p, tools), m.input_hash)
    if ~o.Force
        error('toolkit:stale', 'project changed since the last build: run toolkit build (Force true flashes build %s anyway).', m.build_id);
    end
    warning('toolkit:stale', 'project changed since build %s: flashing it anyway (Force true).', m.build_id);
end
port = o.Port;
if isempty(port), port = loc.Port; end
if isempty(port)
    [st, out] = tk.run({loc.Flash, '--find'});
    b = splitlines(strtrim(out));
    if st ~= 0, error('toolkit:noBoard', '%s', strtrim(out)); end
    if numel(b) > 1
        error('toolkit:noBoard', 'More than one RP2040 connected (%s): give Port.', strjoin(b, '; '));
    end
end
out = splitlines(strtrim(tk.run({loc.Flash, uf2, port})));
dev = out{end};
got = ask_build(dev);
want = sprintf('build %s %s', p.name, m.build_id);
if ~strcmp(got, want)
    error('toolkit:flash', 'Flashed %s, but the board on %s answers "%s" (expected "%s").', m.uf2, dev, got, want);
end
fprintf('toolkit flash: %s on %s runs build %s.\n', p.name, dev, m.build_id);
end

function l = ask_build(dev)
% 'v' -> "build <name> <id>"; USB may take a moment after the reboot
l = '';
for k = 1:20
    try
        s = serialport(dev, 115200, 'Timeout', 0.5);
        flush(s);
        write(s, 'v', 'char');
        l = strtrim(char(readline(s)));
        clear s
        if startsWith(l, 'build '), return; end
    catch
    end
    pause(0.25);
end
end
