function [proj, root, p] = ctx()
%CTX The open toolkit project: project object, root folder and project.json (validated by the
%   caller). Errors when no project is open or it has no project.json.
try
    proj = currentProject();
catch
    error('toolkit:noProject', 'Open a toolkit project first (openProject).');
end
root = char(proj.RootFolder);
if ~isfile(fullfile(root, 'project.json'))
    error('toolkit:noProject', '%s has no project.json: not a toolkit project.', root);
end
p = tk.json_read(fullfile(root, 'project.json'));
end
