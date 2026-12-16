function txn(root, paths, fn)
%TXN Run fn() as one transaction over PATHS (files or folders, relative to ROOT), docs/manager_design.md
%   section 4 "Transactions": snapshot them into work/txn first; on any error close the models
%   loaded from them and the project's dictionaries without saving, delete the files fn created under them,
%   restore the snapshot and rethrow the error.
snap = fullfile(root, 'work', 'txn');
if isfolder(snap)                                   % left by a change MATLAB did not finish (crash, kill)
    error('toolkit:txnPending', ['work/txn holds the files from before an interrupted change. Compare ' ...
        'with git status: to undo the change, copy its contents over the project; then delete work/txn ' ...
        'and run the command again.']);
end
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
    % every dictionary of the project, not only the restored ones: a dictionary that references a
    % restored one keeps the old copy cached ("changed on the disk"). tk.refuse_unsaved made sure
    % none had unsaved changes before the transaction.
    for pass = 1:3                                      % referencing dictionaries first
        open = Simulink.data.dictionary.getOpenDictionaryPaths();
        for f = open(startsWith(open, [root filesep]))'
            [~, n, e] = fileparts(f{1});
            try
                Simulink.data.dictionary.closeAll([n e], '-discard');
            catch                                       % still referenced: next pass
            end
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
