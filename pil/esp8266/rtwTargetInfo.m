function rtwTargetInfo(tr)
%RTWTARGETINFO Registers the ESP8266 toolchain and its PIL connectivity (after setup_esp8266_pil).
tr.registerTargetInfo(@loc_toolchain);
tr.registerTargetInfo(@loc_pil);
end

function config = loc_toolchain
p = esp8266pil.paths();
config = coder.make.ToolchainInfoRegistry.empty;
f = fullfile(p.Build, 'esp8266_gcc_toolchain.mat');
if ~isfile(f), return; end                                           % setup_esp8266_pil not run yet
config = coder.make.ToolchainInfoRegistry;
config.Name = p.Toolchain;
config.FileName = f;
config.TargetHWDeviceType = {p.Device};
config.Platform = {'glnxa64'};
end

function config = loc_pil
p = esp8266pil.paths();
config = rtw.connectivity.ConfigRegistry;
config.ConfigName = 'ESP8266 PIL (UART)';
config.ConfigClass = 'esp8266pil.ConnectivityConfig';
config.SystemTargetFile = {'ert.tlc'};
config.Toolchain = {p.Toolchain};
config.TargetHWDeviceType = {p.Device};
end
