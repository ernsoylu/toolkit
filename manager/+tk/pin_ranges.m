function t = pin_ranges(pins)
%PIN_RANGES 'GP0..GP22, GP25..GP28' for a list of pin numbers ('-' when empty).
pins = unique(pins);
if isempty(pins), t = '-'; return; end
cut = [0 find(diff(pins) > 1) numel(pins)];
r = cell(1, numel(cut) - 1);
for k = 1:numel(r)
    lo = pins(cut(k) + 1);
    hi = pins(cut(k + 1));
    if lo == hi, r{k} = sprintf('GP%d', lo); else, r{k} = sprintf('GP%d..GP%d', lo, hi); end
end
t = strjoin(r, ', ');
end
