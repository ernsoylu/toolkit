function setting(varargin)
%SETTING toolkit set watchdog_ms <ms>
%   A firmware setting of the project (project.json), checked and applied like every change (one
%   transaction, generate). The only one: watchdog_ms, the hardware watchdog timeout (longer than
%   the slowest task, at most 8388 ms). Also the "Toolkit" tab in Model Settings (tk.stf_apply).
pos = tk.args(varargin, struct(), 2);
[proj, root, p] = tk.ctx();
switch pos{1}
    case 'watchdog_ms'
        v = pos{2};
        if ischar(v), v = str2double(v); end
        p.watchdog_ms = v;
    otherwise
        error('toolkit:usage', 'set: unknown setting "%s" (known: watchdog_ms).', pos{1});
end
tk.save(proj, root, p, {});
fprintf('toolkit set: watchdog_ms = %d\n', p.watchdog_ms);
end
