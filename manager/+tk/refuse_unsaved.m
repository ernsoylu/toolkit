function refuse_unsaved(root, p)
%REFUSE_UNSAVED A transaction discards unsaved edits of the project's dictionaries on failure
%   (tk.txn closes them all) and overwrites the wrapper: refuse while any is loaded with unsaved
%   changes.
% ponytail: no `Discard true` override yet (docs/manager_design.md "Transactions" step 2); add it when a
% user needs to throw such changes away from the command line.
open = Simulink.data.dictionary.getOpenDictionaryPaths();
for f = open(startsWith(open, [root filesep]))'
    if Simulink.data.dictionary.open(f{1}).HasUnsavedChanges
        error('toolkit:unsaved', '%s has unsaved changes: save or discard them first.', f{1}(numel(root)+2:end));
    end
end
w = [p.name '_wrapper'];
if bdIsLoaded(w) && strcmp(get_param(w, 'Dirty'), 'on')
    error('toolkit:unsaved', '%s has unsaved changes: save or close it first.', w);
end
end
