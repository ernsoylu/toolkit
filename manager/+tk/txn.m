function txn(root, paths, fn)
%TXN Run fn() as one transaction over PATHS (files or folders, relative to ROOT), next_steps.md
%   section 4 "Transactions": snapshot them into work/txn first; on any error close the models
%   and dictionaries loaded from them without saving, delete the files fn created under them,
%   restore the snapshot and rethrow the error.
snap = fullfile(root, 'work', 'txn');
if isfolder(snap), rmdir(snap, 's'); end
mkdir(snap);
before = {};
for k = 1:numel(paths)
    src = fullfile(root, paths{k});
    if isfile(src) || isfolder(src)
        dst = fullfile(snap, paths{k});
        if ~isfolder(fileparts(dst)), mkdir(fileparts(dst)); end
        copyfile(src, dst);
    end
    before = [before; files(src)]; %#ok<AGROW>
end
try
    fn();
catch me
    fprintf(2, 'Failed: %s\nRolling back %s.\n', me.message, strjoin(paths, ', '));
    full = cellfun(@(p) fullfile(root, p), paths, 'UniformOutput', false);
    for m = find_system('type', 'block_diagram')'
        if startsWith(get_param(m{1}, 'FileName'), full), close_system(m{1}, 0); end
    end
    for k = find(endsWith(paths, '.sldd'))
        [~, n, e] = fileparts(paths{k});
        try
            Simulink.data.dictionary.closeAll([n e], '-discard');
        catch                                           % not open
        end
    end
    for k = 1:numel(full)
        cur = files(full{k});
        cellfun(@delete, setdiff(cur, before));
        if isfolder(full{k}) && ~isfolder(fullfile(snap, paths{k})) && isempty(files(full{k}))
            rmdir(full{k}, 's');                         % folder created by fn
        end
        s = fullfile(snap, paths{k});
        if isfile(s) || isfolder(s), copyfile(s, full{k}, 'f'); end
    end
    rmdir(snap, 's');
    rethrow(me);
end
rmdir(snap, 's');
end

function f = files(p)
% all files under p (or p itself), absolute paths
if isfile(p)
    f = {p};
elseif isfolder(p)
    d = dir(fullfile(p, '**', '*'));
    d = d(~[d.isdir]);
    f = fullfile({d.folder}', {d.name}');
else
    f = {};
end
end
