function f = pin_window(visible)
%PIN_WINDOW Pin mapping of the open project's board (G3): one row per interface, its kind and
%   settings, and a list of the pins it may take (tk.pin_rows: free pins that fit, on-board parts by
%   name, "(none)"). A change runs toolkit io assign / io unassign: one transaction, exactly as on
%   the command line; a refused change shows the error and the row goes back. Opened by
%   toolkit io window and Model Settings > Code Generation > Toolkit > Pin mapping. VISIBLE false:
%   no window on screen (tests).
if nargin < 1, visible = true; end
[~, ~, p] = tk.ctx();
f = uifigure('Name', sprintf('Pin mapping: %s', p.name), 'Visible', visible);
fill(f);
end

function fill(f)
delete(f.Children);
[~, ~, p] = tk.ctx();
f.UserData = p;                                     % the project as shown: change() checks it
[rows, b] = tk.pin_rows(p);
g = uigridlayout(f, [numel(rows) + 2, 4], 'RowHeight', repmat({'fit'}, 1, numel(rows) + 2), ...
    'ColumnWidth', {'fit', 'fit', '1x', 150}, 'Scrollable', 'on');
for h = {'interface', 'kind', 'settings', sprintf('pin (%s)', p.board)}
    uilabel(g, 'Text', h{1}, 'FontWeight', 'bold');
end
for r = rows
    uilabel(g, 'Text', r.name);
    uilabel(g, 'Text', r.kind);
    uilabel(g, 'Text', r.settings, 'WordWrap', 'on');
    v = r.pin;
    if isempty(v), v = '(none)'; end
    d = uidropdown(g, 'Items', [{'(none)'}, r.choices], 'Value', v, 'Tag', r.name, ...
        'Enable', strcmp(b.target, 'rp2040'), 'ValueChangedFcn', @(d, e) change(f, d, e));
    if ~isempty(r.at), d.Tooltip = sprintf('%s is on %s', r.pin, r.at); end
end
if strcmp(b.target, 'rp2040')
    t = arrayfun(@(x) sprintf('on-board %s on %s: %s (%s)', x.name, tk.pin_ranges(x.pins), x.note, ...
        strjoin(x.kinds, ' / ')), b.resources, 'UniformOutput', false);
    t = strjoin(t, newline);
else
    t = sprintf('%s target: pins not implemented yet (models and wrapper are ready).', upper(b.target));
end
l = uilabel(g, 'Text', t, 'WordWrap', 'on');
l.Layout.Column = [1 4];
end

function change(f, d, e)
[~, ~, p] = tk.ctx();
if ~isequal(p, f.UserData)                          % changed outside the window: never act on old rows
    fill(f);
    say(f, 'The project changed outside this window: the pins are reloaded, nothing was changed.');
    return
end
try
    if strcmp(e.Value, '(none)')
        toolkit('io', 'unassign', d.Tag);
    else
        toolkit('io', 'assign', d.Tag, e.Value);
    end
catch me
    d.Value = e.PreviousValue;
    say(f, me.message);
    return
end
fill(f);                                            % the other rows' free pins changed
end

function say(f, msg)
if f.Visible
    uialert(f, msg, 'Pin not changed');
else                                                % uialert needs a visible window (tests)
    fprintf('pin window: %s\n', msg);
end
end
