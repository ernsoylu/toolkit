function rtwTargetInfo(tr)
%RTWTARGETINFO Registers the RP2040 toolchain and its PIL connectivity (after setup_rp2040_pil).
tr.registerTargetInfo(@loc_toolchain);
tr.registerTargetInfo(@loc_pil);
end

function config = loc_toolchain
p = rp2040pil.paths();
config = coder.make.ToolchainInfoRegistry.empty;
f = fullfile(p.Build, 'rp2040_gcc_toolchain.mat');
if ~isfile(f), return; end                                           % setup_rp2040_pil not run yet
config = coder.make.ToolchainInfoRegistry;
config.Name = p.Toolchain;
config.FileName = f;
config.TargetHWDeviceType = {'ARM Compatible->ARM Cortex-M'};
config.Platform = {'glnxa64'};
end

function config = loc_pil
config = rtw.connectivity.ConfigRegistry;
config.ConfigName = 'RP2040 PIL (USB serial)';
config.ConfigClass = 'rp2040pil.ConnectivityConfig';
config.SystemTargetFile = {'ert.tlc'};
config.Toolchain = {rp2040pil.paths().Toolchain};
config.TargetHWDeviceType = {'ARM Compatible->ARM Cortex-M'};
end
