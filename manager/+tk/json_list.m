function c = json_list(x)
%JSON_LIST A list field as a 1xN cell array: [] -> {}, struct array -> cells, cell -> row.
if isempty(x)
    c = {};
elseif isstruct(x)
    c = num2cell(x(:)');
else
    c = x(:)';
end
end
