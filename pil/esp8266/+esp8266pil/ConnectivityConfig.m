classdef ConnectivityConfig < rtw.connectivity.Config
%CONNECTIVITYCONFIG PIL on an ESP8266 over its USB-serial bridge (UART0): the PIL application
% (generated code + PIL main + the ESP8266_RTOS_SDK libraries) is built with the ESP8266 toolchain,
% flashed by esp8266pil.Launcher and driven through MATLAB's serial rtiostream.
    methods
        function this = ConnectivityConfig(componentArgs)
            framework = rp2040pil.TargetApplicationFramework(componentArgs);   % generic: PIL main only
            builder = rtw.connectivity.MakefileBuilder(componentArgs, framework, '.elf');
            launcher = esp8266pil.Launcher(componentArgs, builder);
            [~, ~, ext] = coder.BuildConfig.getStdLibInfo;
            comm = rtw.connectivity.RtIOStreamHostCommunicator(componentArgs, launcher, ['libmwrtiostreamserial' ext]);
            comm.setInitCommsTimeout(20);
            comm.setTimeoutRecvSecs(60);
            launcher.Comm = comm;                                    % gets the port after flashing
            this@rtw.connectivity.Config(componentArgs, builder, launcher, comm);
        end
    end
end
