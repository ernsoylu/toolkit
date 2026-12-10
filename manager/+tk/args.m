function [pos, o] = args(tok, o, npos)
%ARGS Split NPOS positional values and the Key Value options that follow.
%   O holds the defaults; its field names are the known keys (any case). Text values (command
%   syntax) take the class of the default: logical (true / false / 1 / 0), numeric (1000, 0x48,
%   1e-3) or text. Text starting with ~ is expanded to $HOME. Command syntax passes double quotes
%   literally ("pico" arrives with its quotes): one surrounding pair is removed. A value with spaces
%   or commas needs single quotes there: toolkit new ~/w/heater Tasks 'fast:0.01, slow:0.1'.
tok = cellfun(@to_char, tok, 'UniformOutput', false);
if numel(tok) < npos
    error('toolkit:usage', 'Expected %d positional argument(s), got %d.', npos, numel(tok));
end
pos = cellfun(@home, tok(1:npos), 'UniformOutput', false);
kv = tok(npos+1:end);
keys = fieldnames(o);
if mod(numel(kv), 2)
    error('toolkit:usage', 'Options come in Key Value pairs: "%s" has no value.', kv{end});
end
for k = 1:2:numel(kv)
    i = find(strcmpi(keys, kv{k}));
    if ~ischar(kv{k}) || isempty(i)
        error('toolkit:usage', 'Unknown option "%s" (known: %s).', to_text(kv{k}), strjoin(keys, ', '));
    end
    o.(keys{i}) = value(kv{k+1}, o.(keys{i}), keys{i});
end
end

function v = value(v, def, key)
if ~ischar(v), return; end                         % function syntax: already typed
if islogical(def)
    t = find(strcmpi(v, {'true', '1', 'false', '0'}));
    if isempty(t), error('toolkit:usage', '%s: "%s" is not true / false.', key, v); end
    v = t <= 2;
elseif isnumeric(def)
    if startsWith(v, {'0x', '0X'}), n = hex2dec(v(3:end)); else, n = str2double(v); end
    if isempty(n) || isnan(n), error('toolkit:usage', '%s: "%s" is not a number.', key, v); end
    v = n;
else
    v = home(v);
end
end

function x = to_char(x)
if isstring(x) && isscalar(x), x = char(x); end
if ischar(x) && numel(x) >= 2 && x(1) == '"' && x(end) == '"', x = x(2:end-1); end
end

function t = to_text(x)
if ischar(x), t = x; else, t = class(x); end
end

function v = home(v)
if ischar(v) && (strcmp(v, '~') || startsWith(v, '~/')), v = [getenv('HOME') v(2:end)]; end
end
