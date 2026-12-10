function template(src, dst, vars)
%TEMPLATE Write manager/templates/<src> to dst with every {{key}} replaced by vars.key.
txt = fileread(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'templates', src));
for k = fieldnames(vars)'
    txt = strrep(txt, ['{{' k{1} '}}'], vars.(k{1}));
end
left = regexp(txt, '\{\{\w+\}\}', 'match', 'once');
if ~isempty(left), error('toolkit:template', 'Template %s: no value for %s.', src, left); end
tk.write_text(dst, txt);
end
