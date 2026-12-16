function e = endpoints(p, ports)
%ENDPOINTS Every connection endpoint of the project: name (io.<port> or <mod>.<port>), role
%   (producer / consumer), type, dims, owner (module, '' for io) and task (module's, '' for io).
%   An input interface is a producer, an output interface a consumer; a module outport is a
%   producer, an inport a consumer (docs/manager_design.md section 3 "Connections").
e = struct('name', {}, 'role', {}, 'type', {}, 'dims', {}, 'owner', {}, 'task', {});
for k = 1:numel(p.interfaces)
    i = p.interfaces{k};
    kd = tk.kinds(i.kind);
    if isempty(kd), continue; end                  % reported by validate
    role = 'consumer';
    if strcmp(kd.dir, 'in'), role = 'producer'; end
    for r = 1:size(kd.ports, 1)
        e(end+1) = struct('name', ['io.' i.name kd.ports{r, 1}], 'role', role, ...
            'type', kd.ports{r, 2}, 'dims', '1', 'owner', '', 'task', ''); %#ok<AGROW>
    end
end
for k = 1:numel(p.modules)
    m = p.modules{k};
    if ~isfield(ports, m.name), continue; end
    for d = {'in', 'consumer'; 'out', 'producer'}'
        for q = ports.(m.name).(d{1})
            dims = q.dims;
            if strcmp(dims, '-1'), dims = '1'; end
            e(end+1) = struct('name', [m.name '.' q.name], 'role', d{2}, 'type', q.type, ...
                'dims', dims, 'owner', m.name, 'task', m.task); %#ok<AGROW>
        end
    end
end
end
