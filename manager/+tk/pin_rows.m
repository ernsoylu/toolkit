function [rows, b] = pin_rows(p)
%PIN_ROWS Each interface with its pin on the project's board and the pins it may take (io list and
%   the pin mapping window, tk.pin_window). Fields: name, kind, settings (text), pin ('GP15',
%   'onboard:led' or ''), at (the GPIO of an on-board part, 'GP25'), free (GPIOs that fit the kind
%   and are not used) and choices ({'GP<n>' ..., 'onboard:<r>' ...}: the free pins, the on-board
%   parts that take the kind and are not used, and the current pin). B: the board (tk.boards).
%   Boards of other targets: no pins, no choices (not implemented yet).
b = tk.boards(p.board);
fit = @(k) [];
a = struct('name', {}, 'pin', {}, 'onboard', {}, 'kind', {});
if strcmp(b.target, 'rp2040'), [a, fit] = tk.assignments(p, p.board); end
used = [a.pin, [a(strcmp({a.kind}, 'ENC')).pin] + 1];
taken = {a.onboard};
rows = struct('name', {}, 'kind', {}, 'settings', {}, 'pin', {}, 'at', {}, 'free', {}, 'choices', {});
for k = 1:numel(p.interfaces)
    i = p.interfaces{k};
    f = setdiff(fieldnames(i), {'name', 'kind'}, 'stable');
    r = struct('name', i.name, 'kind', i.kind, ...
        'settings', strjoin(cellfun(@(x) sprintf('%s=%s', x, jsonencode(i.(x))), f, 'UniformOutput', false), ' '), ...
        'pin', '', 'at', '', 'free', setdiff(fit(i.kind), used), 'choices', {{}});
    j = find(strcmp({a.name}, i.name), 1);
    if ~isempty(j) && ~isempty(a(j).onboard)
        r.pin = ['onboard:' a(j).onboard];
        r.at = sprintf('GP%d', a(j).pin);
    elseif ~isempty(j)
        r.pin = sprintf('GP%d', a(j).pin);
    end
    if strcmp(b.target, 'rp2040')
        ob = b.resources(arrayfun(@(x) any(strcmp(x.kinds, i.kind)) && ~any(strcmp(taken, x.name)), b.resources));
        r.choices = [arrayfun(@(x) sprintf('GP%d', x), r.free, 'UniformOutput', false), ...
            strcat('onboard:', {ob.name})];
        if ~isempty(r.pin), r.choices = [{r.pin}, r.choices]; end
    end
    rows(end+1) = r; %#ok<AGROW>
end
end
