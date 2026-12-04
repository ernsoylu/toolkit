classdef ConnectivityConfig < rtw.connectivity.Config
%CONNECTIVITYCONFIG PIL on an RP2040 over its USB CDC port: the PIL application (generated code +
% PIL main + libpico_pil.a) is built with the RP2040 toolchain, flashed by rp2040pil.Launcher and
% driven through MATLAB's serial rtiostream on the port the launcher finds after flashing.
    methods
        function this = ConnectivityConfig(componentArgs)
            framework = rp2040pil.TargetApplicationFramework(componentArgs);
            builder = rtw.connectivity.MakefileBuilder(componentArgs, framework, '.elf');
            launcher = rp2040pil.Launcher(componentArgs, builder);
            [~, ~, ext] = coder.BuildConfig.getStdLibInfo;
            comm = rtw.connectivity.RtIOStreamHostCommunicator(componentArgs, launcher, ['libmwrtiostreamserial' ext]);
            comm.setInitCommsTimeout(20);
            comm.setTimeoutRecvSecs(60);
            launcher.Comm = comm;                                    % gets the port after flashing
            this@rtw.connectivity.Config(componentArgs, builder, launcher, comm);
        end
    end
end
