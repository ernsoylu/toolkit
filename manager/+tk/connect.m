function connect(sub, varargin)
%CONNECT toolkit connect <producer> <consumer> | toolkit disconnect <producer> <consumer>
%        toolkit connect auto [Yes true]
%   Endpoints: io.<interface> or <module>.<port> (docs/manager_design.md section 3 "Connections").
%   auto proposes the unambiguous name matches for consumers without a producer, prints them and
%   saves them after confirmation (or with Yes true); nothing is wired by name unless saved.
[proj, root, p] = tk.ctx();
switch sub
    case 'connect'
        [pos, ~] = tk.args(varargin, struct(), 2);
        p.connections{end+1} = struct('producer', pos{1}, 'consumer', pos{2});
        tk.save(proj, root, p, {});
        fprintf('toolkit connect: %s -> %s\n', pos{1}, pos{2});
    case 'disconnect'
        [pos, ~] = tk.args(varargin, struct(), 2);
        i = find(cellfun(@(c) strcmp(c.producer, pos{1}) && strcmp(c.consumer, pos{2}), p.connections), 1);
        if isempty(i), error('toolkit:invalid', 'disconnect: no connection %s -> %s.', pos{1}, pos{2}); end
        p.connections(i) = [];
        tk.save(proj, root, p, {});
        fprintf('toolkit disconnect: %s -> %s\n', pos{1}, pos{2});
    case 'auto'
        [~, o] = tk.args(varargin, struct('Yes', false), 0);
        e = tk.endpoints(p, tk.ports(root, p));
        fed = cellfun(@(c) c.consumer, p.connections, 'UniformOutput', false);
        prod = e(strcmp({e.role}, 'producer'));
        short = @(n) regexprep(n, '^.*\.', '');
        new = {};
        for c = e(strcmp({e.role}, 'consumer') & ~ismember({e.name}, fed))
            m = prod(strcmp(cellfun(short, {prod.name}, 'UniformOutput', false), short(c.name)) & ...
                ~strcmp({prod.owner}, c.owner) & ~(cellfun(@isempty, {prod.owner}) & isempty(c.owner)));
            if isscalar(m) && strcmp(m.type, c.type) && strcmp(m.dims, c.dims)
                new{end+1} = struct('producer', m.name, 'consumer', c.name); %#ok<AGROW>
                fprintf('  propose  %s -> %s\n', m.name, c.name);
            elseif numel(m) > 1
                fprintf('  ambiguous %s: %s\n', c.name, strjoin({m.name}, ', '));
            elseif isscalar(m)
                fprintf('  type mismatch %s (%s) -> %s (%s)\n', m.name, m.type, c.name, c.type);
            end
        end
        if isempty(new), fprintf('toolkit connect auto: nothing to propose.\n'); return; end
        if ~o.Yes
            try
                a = input(sprintf('Save these %d connection(s)? y/n: ', numel(new)), 's');
            catch
                a = '';
            end
            if ~strcmpi(strtrim(a), 'y'), fprintf('toolkit connect auto: nothing saved.\n'); return; end
        end
        p.connections = [p.connections new];
        tk.save(proj, root, p, {});
        fprintf('toolkit connect auto: %d connection(s) saved.\n', numel(new));
    otherwise
        error('toolkit:usage', 'connect: <producer> <consumer> or auto.');
end
end
