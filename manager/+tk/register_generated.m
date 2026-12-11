function register_generated(proj, root, p)
%REGISTER_GENERATED Add the generated files to the project once (after a successful transaction).
for f = {fullfile(root, 'wrapper', [p.name '_wrapper.slx']), fullfile(root, 'target', tk.boards(p.board).target, 'README.md')}
    if isempty(findFile(proj, f{1})), addFile(proj, f{1}); end
end
end
