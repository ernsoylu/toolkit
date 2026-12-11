function register_generated(proj, root, p)
%REGISTER_GENERATED Add the generated files to the project once (after a successful transaction).
d = dir(fullfile(root, 'target', tk.boards(p.board).target, '*'));
f = [{fullfile(root, 'wrapper', [p.name '_wrapper.slx'])}, fullfile({d(~[d.isdir]).folder}, {d(~[d.isdir]).name})];
for k = 1:numel(f)
    if isempty(findFile(proj, f{k})), addFile(proj, f{k}); end
end
end
