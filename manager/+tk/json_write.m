function json_write(file, p)
%JSON_WRITE Write project.json. List fields are written as JSON arrays (a cell array always
%   encodes as an array; a 1-element struct array would encode as an object).
for f = {'tasks', 'modules', 'interfaces', 'connections'}
    if isfield(p, f{1}), p.(f{1}) = tk.json_list(p.(f{1})); end
end
tk.write_text(file, [jsonencode(p, 'PrettyPrint', true) newline]);
end
