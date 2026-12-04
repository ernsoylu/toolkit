classdef Launcher < rtw.connectivity.Launcher
%LAUNCHER Flashes the PIL application: elf -> bin (esptool elf2image, image version 3 as the SDK),
% then bootloader + partition table + application over the USB-serial bridge (the bridge's
% DTR/RTS enter the ROM bootloader and reset the board afterwards). The port is passed to the
% host communicator; opening it does not reset the board.
    properties
        Comm                                                         % rtw.connectivity.RtIOStreamHostCommunicator
    end
    methods
        function this = Launcher(componentArgs, builder)
            this@rtw.connectivity.Launcher(componentArgs, builder);
        end
        function startApplication(this)
            p = esp8266pil.paths();
            b = esp8266pil.findBoard();
            assert(~isempty(b.Port), 'esp8266pil:noBoard', 'No ESP8266 found (USB-serial bridge): check the cable or set ESP8266_PIL_PORT.');
            elf = this.getBuilder.getApplicationExecutable;
            bin = regexprep(elf, '\.elf$', '.bin');
            % env -u LD_LIBRARY_PATH: keep MATLAB's own libraries away from the SDK's Python
            esptool = sprintf('env -u LD_LIBRARY_PATH "%s" -W ignore "%s" --chip esp8266', p.Python, p.Esptool);
            [st, out] = system(sprintf('%s elf2image %s --version=3 -o "%s" "%s"', esptool, p.FlashArgs, bin, elf));
            assert(st == 0, 'esp8266pil:bin', 'esptool elf2image failed:\n%s', out);
            f = dir(bin); assert(f.bytes > 65536, 'esp8266pil:emptyImage', ...
                '%s is only %d bytes: the SDK libraries were not linked (rerun setup_esp8266_pil).', bin, f.bytes);
            [st, out] = system(sprintf(['timeout 120 %s -p %s -b 460800 --after hard_reset write_flash %s ' ...
                '0x0 "%s" 0x8000 "%s" 0x10000 "%s"'], esptool, b.Port, p.FlashArgs, ...
                fullfile(p.Build, 'bootloader', 'bootloader.bin'), ...
                fullfile(p.Build, 'partition_table', 'partition-table.bin'), bin));
            assert(st == 0, 'esp8266pil:flash', 'Flashing the ESP8266 failed:\n%s', out);
            pause(1);                                                % ROM boot message (74880 baud) is over
            this.Comm.setOpenRtIOStreamArgList({'-port', b.Port, '-baud', num2str(p.Baud)});
        end
        function stopApplication(~)
        end
    end
end
