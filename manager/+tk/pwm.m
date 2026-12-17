function c = pwm(freq, clk, field)
%PWM RP2040 PWM slice setting for a frequency (docs/manager_design.md Phase 4): f = clk / (div * top),
%   div = div16 / 16 in [1, 255 + 15/16], top = wrap + 1 <= 65535 (so a 100 % level = top fits
%   the 16-bit compare). The smallest divider wins (highest resolution). Errors (toolkit:invalid,
%   naming FIELD) when the achieved frequency is off by more than 0.1 % or the resolution is
%   coarser than 1 % (wrap < 99).
%   c.div16, c.top, c.achieved (Hz)
if nargin < 3, field = 'freq'; end
div16 = max(16, ceil(clk * 16 / (freq * 65535)));
if div16 > 4095
    error('toolkit:invalid', '%s: %g Hz is below the lowest PWM frequency %.2f Hz (clk_sys %g MHz)', ...
        field, freq, clk / (4095 / 16 * 65535), clk / 1e6);
end
top = round(clk * 16 / (div16 * freq));
c = struct('div16', div16, 'top', top, 'achieved', clk * 16 / (div16 * top));
if top < 100
    error('toolkit:invalid', '%s: %g Hz leaves %d PWM steps (at least 100 needed for 1 %% resolution; max %g Hz)', ...
        field, freq, top, clk / 100);
end
if abs(c.achieved - freq) > 1e-3 * freq
    error('toolkit:invalid', '%s: %g Hz is not reachable within 0.1 %% (nearest %.4g Hz)', field, freq, c.achieved);
end
end
