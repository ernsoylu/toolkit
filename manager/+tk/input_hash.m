function [h, lst] = input_hash(root, p, tools)
%INPUT_HASH Hash over everything the firmware depends on (docs/manager_design.md section 4 "Build
%   manifest"): project.json, sldd/*.sldd, every file under modules/<mod>/ of the project's
%   modules, the generated wrapper and target sources, and the tool identities in TOOLS (a struct
%   of text: toolkit commit + dirty flag, SDK and kernel commits, compiler, MATLAB version).
%   lst: the lines that were hashed ('<sha256>  <path>' sorted, then 'tool: value').
t = tk.boards(p.board).target;
f = [{'project.json'}, rel(root, 'sldd', '*.sldd'), rel(root, 'wrapper', [p.name '_wrapper.slx']), ...
     rel(root, fullfile('target', t), '*')];
for k = 1:numel(p.modules)
    f = [f, rel(root, fullfile('modules', p.modules{k}.name), '**/*')]; %#ok<AGROW>
end
f = unique(f);
lst = cell(numel(f), 1);
for k = 1:numel(f)
    lst{k} = sprintf('%s  %s', tk.sha256(tk.read_bytes(fullfile(root, f{k}))), strrep(f{k}, filesep, '/'));
end
for n = fieldnames(tools)'
    lst{end+1} = sprintf('%s: %s', n{1}, tools.(n{1})); %#ok<AGROW>
end
h = tk.sha256(strjoin(lst, newline));
end

function f = rel(root, d, pat)
% files (not folders) matching PAT under root/d, as paths relative to root
x = dir(fullfile(root, d, pat));
x = x(~[x.isdir] & ~endsWith({x.name}, {'.autosave', '.asv', '~'}));   % editor backups
f = cellfun(@(a, b) fullfile(a(numel(root)+2:end), b), {x.folder}, {x.name}, 'UniformOutput', false);
end
