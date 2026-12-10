function ports = ports(root, p, skip)
%PORTS Root ports of the module models: ports.<mod>.in / .out = struct arrays (name, type, dims)
%   in port order. A module owns its interface, so this is read from modules/<mod>/<mod>.slx;
%   a missing model, or a name that resolves to another file, is an error. SKIP: modules being
%   created (no model yet).
if nargin < 3, skip = {}; end
ports = struct();
for k = 1:numel(p.modules)
    m = p.modules{k}.name;
    if any(strcmp(m, skip)), continue; end
    f = fullfile(root, 'modules', m, [m '.slx']);
    if ~isfile(f)
        error('toolkit:invalid', 'modules{%d}: modules/%s/%s.slx is missing (generate never recreates a module).', k, m, m);
    end
    w = which(m);
    if ~strcmp(w, f)
        error('toolkit:invalid', 'modules{%d}: "%s" resolves to %s, not modules/%s/%s.slx.', k, m, w, m, m);
    end
    loaded = bdIsLoaded(m);
    if ~loaded, load_system(f); end
    ports.(m) = struct('in', read(m, 'Inport'), 'out', read(m, 'Outport'));
    if ~loaded, close_system(m, 0); end
end
end

function s = read(m, bt)
b = find_system(m, 'SearchDepth', 1, 'BlockType', bt);
s = struct('name', {}, 'type', {}, 'dims', {});
if isempty(b), return; end
[~, i] = sort(str2double(get_param(b, 'Port')));
b = b(i);
s = struct('name', get_param(b, 'Name'), 'type', get_param(b, 'OutDataTypeStr'), ...
           'dims', get_param(b, 'PortDimensions'));
s = s(:)';
end
