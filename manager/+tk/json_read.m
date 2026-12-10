function p = json_read(file)
%JSON_READ Read project.json. jsondecode returns a struct array for same-key objects, a cell
%   array for mixed keys and [] for an empty list: list fields come back as 1xN cell arrays of
%   structs whatever the case (tk.json_write writes them back as JSON arrays).
p = jsondecode(fileread(file));
for f = {'tasks', 'modules', 'interfaces', 'connections'}
    if isfield(p, f{1}), p.(f{1}) = tk.json_list(p.(f{1})); end
end
end
