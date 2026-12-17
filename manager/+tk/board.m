function board(sub, varargin)
%BOARD toolkit board set <name>
%       Switch the project's board. The interfaces stay; each pin of the old board that fits the
%       new one is carried over (pins already set for the new board win), the others are reported.
%   toolkit board new <name> From <board>
%       A project board target/boards/<name>.json (a custom PCB), copied from a toolkit or project
%       board: edit its gpio / resources, then toolkit board set <name>. Checked like the shipped boards.
[proj, root, p] = tk.ctx();
switch lower(char(sub))
    case 'set'
        pos = tk.args(varargin, struct(), 1);
        n = pos{1};
        b = tk.boards(n);
        if isempty(b)
            error('toolkit:invalid', 'board set: unknown board "%s" (known: %s).', n, strjoin({tk.boards().name}, ', '));
        end
        old = p.board;
        if strcmp(n, old), fprintf('toolkit board set: already on %s.\n', n); return; end
        p.board = n;
        [p, lost] = carry(p, old, n, b);
        tk.save(proj, root, p, {});
        kept = {};
        if isfield(p.assign, n), kept = fieldnames(p.assign.(n))'; end
        fprintf('toolkit board set: %s -> %s, %d of %d interface(s) with a pin\n', old, n, numel(kept), numel(p.interfaces));
        for k = 1:size(lost, 1), fprintf('  %s lost its pin: %s\n', lost{k, 1}, lost{k, 2}); end
        none = setdiff(cellfun(@(i) i.name, p.interfaces, 'UniformOutput', false), [kept lost(:, 1)'], 'stable');
        if ~isempty(none), fprintf('  no pin on %s or %s: %s\n', old, n, strjoin(none, ', ')); end
    case 'new'
        [pos, o] = tk.args(varargin, struct('From', ''), 1);
        n = pos{1};
        tk.check_name(n, 'board', false);           % also a key of project.json assign
        if ~isempty(tk.boards(n)), error('toolkit:invalid', 'board new: board "%s" exists.', n); end
        src = tk.boards(o.From);
        if isempty(o.From) || isempty(src)
            error('toolkit:usage', 'board new: From <board> (known: %s).', strjoin({tk.boards().name}, ', '));
        end
        t = regexprep(fileread(src.file), '"title"\s*:\s*"[^"]*"', ...
            sprintf('"title": "%s (project %s)"', n, p.name), 'once');
        f = fullfile(root, 'target', 'boards', [n '.json']);
        if ~isfolder(fileparts(f)), mkdir(fileparts(f)); end
        tk.write_text(f, t);
        try
            tk.boards(n);
        catch me
            delete(f);
            rethrow(me);
        end
        addFile(proj, f);
        tk.register_boards();
        fprintf('toolkit board new: target/boards/%s.json from %s: edit gpio / resources, then toolkit board set %s\n', n, o.From, n);
    otherwise
        error('toolkit:usage', 'board: set or new.');
end
end

function [p, lost] = carry(p, old, new, b)
% copy each of the old board's pins the new board accepts (one at a time, against its full rules)
lost = cell(0, 2);
if ~isfield(p.assign, old), return; end
src = p.assign.(old);
have = {};
if isfield(p.assign, new), have = fieldnames(p.assign.(new)); end
for n = reshape(setdiff(fieldnames(src), have, 'stable'), 1, [])   % 1 x 0 when all are set: no pass
    if ~strcmp(b.target, 'rp2040')
        lost(end+1, :) = {n{1}, sprintf('%s target: pins not implemented yet', upper(b.target))}; %#ok<AGROW>
        continue
    end
    q = p;
    if ~isfield(q.assign, new), q.assign.(new) = struct(); end
    q.assign.(new).(n{1}) = src.(n{1});
    try
        tk.assignments(q, new);
        p = q;
    catch me
        lost(end+1, :) = {n{1}, me.message}; %#ok<AGROW>
    end
end
end
