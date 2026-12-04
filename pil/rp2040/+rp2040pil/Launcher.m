classdef Launcher < rtw.connectivity.Launcher
%LAUNCHER Flashes the PIL application: elf -> uf2 (picotool), then flash_uf2.sh (1200-baud
% reset into the USB bootloader, copy to the RPI-RP2 drive, wait for the CDC port). The board
% is found by its USB vendor id; the port it comes back on is passed to the host communicator.
    properties
        Comm                                                         % rtw.connectivity.RtIOStreamHostCommunicator
    end
    methods
        function this = Launcher(componentArgs, builder)
            this@rtw.connectivity.Launcher(componentArgs, builder);
        end
        function startApplication(this)
            p = rp2040pil.paths();
            elf = this.getBuilder.getApplicationExecutable;
            uf2 = regexprep(elf, '\.elf$', '.uf2');
            % env -u LD_LIBRARY_PATH: MATLAB's own libstdc++ is older than the one picotool needs
            [st, out] = system(sprintf('env -u LD_LIBRARY_PATH "%s" uf2 convert "%s" "%s" --family rp2040', p.Picotool, elf, uf2));
            assert(st == 0, 'rp2040pil:uf2', 'picotool uf2 convert failed:\n%s', out);
            [st, out] = system(sprintf('env -u LD_LIBRARY_PATH timeout 60 "%s" "%s" "%s"', p.Flash, uf2, p.Port));
            assert(st == 0, 'rp2040pil:flash', 'Flashing the RP2040 failed:\n%s', out);
            lines = splitlines(strtrim(out)); port = char(lines{end});        % the script prints the port last
            this.Comm.setOpenRtIOStreamArgList({'-port', port, '-baud', '115200'});
        end
        function stopApplication(~)
        end
    end
end
