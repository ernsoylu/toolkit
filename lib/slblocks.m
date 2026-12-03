function blkStruct = slblocks
%SLBLOCKS Show lib.slx as "toolkit" in the Simulink Library Browser.
Browser.Library = 'lib';
Browser.Name    = 'toolkit';
blkStruct.Browser = Browser;
end
