// cells7.v - the cells of a 7 series device that a netlist of the AXI DMA contains, as short models for the simulation.
// The block RAM only as the AXI DMA uses it: one side writes 72 bits, the other one reads them.
module GND (output G); assign G = 0; endmodule
module VCC (output P); assign P = 1; endmodule
module LUT1 (input I0, output O);
  parameter [1:0] INIT = 0;
  assign O = INIT[{I0}];
endmodule
module LUT2 (input I0, input I1, output O);
  parameter [3:0] INIT = 0;
  assign O = INIT[{I1, I0}];
endmodule
module LUT3 (input I0, input I1, input I2, output O);
  parameter [7:0] INIT = 0;
  assign O = INIT[{I2, I1, I0}];
endmodule
module LUT4 (input I0, input I1, input I2, input I3, output O);
  parameter [15:0] INIT = 0;
  assign O = INIT[{I3, I2, I1, I0}];
endmodule
module LUT5 (input I0, input I1, input I2, input I3, input I4, output O);
  parameter [31:0] INIT = 0;
  assign O = INIT[{I4, I3, I2, I1, I0}];
endmodule
module LUT6 (input I0, input I1, input I2, input I3, input I4, input I5, output O);
  parameter [63:0] INIT = 0;
  assign O = INIT[{I5, I4, I3, I2, I1, I0}];
endmodule
module FDRE (input C, CE, D, R, output reg Q);
  parameter [0:0] INIT = 0, IS_C_INVERTED = 0, IS_D_INVERTED = 0, IS_R_INVERTED = 0;
  initial Q = INIT;
  always @(posedge C) if (R ^ IS_R_INVERTED) Q <= 0; else if (CE) Q <= D ^ IS_D_INVERTED;
endmodule
module FDSE (input C, CE, D, S, output reg Q);
  parameter [0:0] INIT = 1, IS_C_INVERTED = 0, IS_D_INVERTED = 0, IS_S_INVERTED = 0;
  initial Q = INIT;
  always @(posedge C) if (S ^ IS_S_INVERTED) Q <= 1; else if (CE) Q <= D ^ IS_D_INVERTED;
endmodule
module SRL16E (input A0, A1, A2, A3, CE, CLK, D, output Q);
  parameter [15:0] INIT = 0;
  parameter [0:0] IS_CLK_INVERTED = 0;
  reg [15:0] r = INIT;
  assign Q = r[{A3, A2, A1, A0}];
  always @(posedge CLK) if (CE) r <= {r[14:0], D};
endmodule
module CARRY4 (output [3:0] CO, O, input CI, CYINIT, input [3:0] DI, S);
  wire c = CI | CYINIT;
  assign CO[0] = S[0] ? c : DI[0], CO[1] = S[1] ? CO[0] : DI[1], CO[2] = S[2] ? CO[1] : DI[2], CO[3] = S[3] ? CO[2] : DI[3];
  assign O = S ^ {CO[2:0], c};
endmodule
module RAM32X1D (output DPO, SPO, input A0, A1, A2, A3, A4, D, DPRA0, DPRA1, DPRA2, DPRA3, DPRA4, WCLK, WE);
  parameter [31:0] INIT = 0;
  parameter [0:0] IS_WCLK_INVERTED = 0;
  reg [31:0] r = INIT;
  assign SPO = r[{A4, A3, A2, A1, A0}], DPO = r[{DPRA4, DPRA3, DPRA2, DPRA1, DPRA0}];
  always @(posedge WCLK) if (WE) r[{A4, A3, A2, A1, A0}] <= D;
endmodule
module RAM32M (output [1:0] DOA, DOB, DOC, DOD, input [4:0] ADDRA, ADDRB, ADDRC, ADDRD, input [1:0] DIA, DIB, DIC, DID, input WCLK, WE);
  parameter [63:0] INIT_A = 0, INIT_B = 0, INIT_C = 0, INIT_D = 0;
  parameter [0:0] IS_WCLK_INVERTED = 0;
  reg [63:0] a = INIT_A, b = INIT_B, c = INIT_C, d = INIT_D;
  assign DOA = a[2 * ADDRA +: 2], DOB = b[2 * ADDRB +: 2], DOC = c[2 * ADDRC +: 2], DOD = d[2 * ADDRD +: 2];
  always @(posedge WCLK) if (WE) begin
    a[2 * ADDRD +: 2] <= DIA; b[2 * ADDRD +: 2] <= DIB; c[2 * ADDRD +: 2] <= DIC; d[2 * ADDRD +: 2] <= DID;
  end
endmodule
module RAMB36E1 (
    input CLKARDCLK, CLKBWRCLK, ENARDEN, ENBWREN, REGCEAREGCE, REGCEB, RSTRAMARSTRAM, RSTRAMB, RSTREGARSTREG, RSTREGB,
    input CASCADEINA, CASCADEINB, INJECTDBITERR, INJECTSBITERR,
    input [15:0] ADDRARDADDR, ADDRBWRADDR, input [31:0] DIADI, DIBDI, input [3:0] DIPADIP, DIPBDIP, WEA, input [7:0] WEBWE,
    output [31:0] DOADO, DOBDO, output [3:0] DOPADOP, DOPBDOP, output [7:0] ECCPARITY, output [8:0] RDADDRECC,
    output CASCADEOUTA, CASCADEOUTB, DBITERR, SBITERR);
  parameter DOA_REG = 0, DOB_REG = 0, EN_ECC_READ = "FALSE", EN_ECC_WRITE = "FALSE", RAM_EXTENSION_A = "NONE", RAM_EXTENSION_B = "NONE",
    RAM_MODE = "SDP", RDADDR_COLLISION_HWCONFIG = "DELAYED_WRITE", READ_WIDTH_A = 72, READ_WIDTH_B = 0, RSTREG_PRIORITY_A = "RSTREG",
    RSTREG_PRIORITY_B = "RSTREG", SIM_COLLISION_CHECK = "ALL", SIM_DEVICE = "7SERIES", SRVAL_A = 36'h0, SRVAL_B = 36'h0,
    WRITE_MODE_A = "WRITE_FIRST", WRITE_MODE_B = "WRITE_FIRST", WRITE_WIDTH_A = 0, WRITE_WIDTH_B = 72;
  parameter INITP_00 = 256'h0, INITP_01 = 256'h0, INITP_02 = 256'h0, INITP_03 = 256'h0, INITP_04 = 256'h0, INITP_05 = 256'h0, INITP_06 = 256'h0, INITP_07 = 256'h0, INITP_08 = 256'h0, INITP_09 = 256'h0, INITP_0A = 256'h0, INITP_0B = 256'h0, INITP_0C = 256'h0, INITP_0D = 256'h0, INITP_0E = 256'h0, INITP_0F = 256'h0, INIT_A = 36'h0, INIT_B = 36'h0;
  parameter INIT_00 = 256'h0, INIT_01 = 256'h0, INIT_02 = 256'h0, INIT_03 = 256'h0, INIT_04 = 256'h0, INIT_05 = 256'h0, INIT_06 = 256'h0, INIT_07 = 256'h0, INIT_08 = 256'h0, INIT_09 = 256'h0, INIT_0A = 256'h0, INIT_0B = 256'h0, INIT_0C = 256'h0, INIT_0D = 256'h0, INIT_0E = 256'h0, INIT_0F = 256'h0;
  parameter INIT_10 = 256'h0, INIT_11 = 256'h0, INIT_12 = 256'h0, INIT_13 = 256'h0, INIT_14 = 256'h0, INIT_15 = 256'h0, INIT_16 = 256'h0, INIT_17 = 256'h0, INIT_18 = 256'h0, INIT_19 = 256'h0, INIT_1A = 256'h0, INIT_1B = 256'h0, INIT_1C = 256'h0, INIT_1D = 256'h0, INIT_1E = 256'h0, INIT_1F = 256'h0;
  parameter INIT_20 = 256'h0, INIT_21 = 256'h0, INIT_22 = 256'h0, INIT_23 = 256'h0, INIT_24 = 256'h0, INIT_25 = 256'h0, INIT_26 = 256'h0, INIT_27 = 256'h0, INIT_28 = 256'h0, INIT_29 = 256'h0, INIT_2A = 256'h0, INIT_2B = 256'h0, INIT_2C = 256'h0, INIT_2D = 256'h0, INIT_2E = 256'h0, INIT_2F = 256'h0;
  parameter INIT_30 = 256'h0, INIT_31 = 256'h0, INIT_32 = 256'h0, INIT_33 = 256'h0, INIT_34 = 256'h0, INIT_35 = 256'h0, INIT_36 = 256'h0, INIT_37 = 256'h0, INIT_38 = 256'h0, INIT_39 = 256'h0, INIT_3A = 256'h0, INIT_3B = 256'h0, INIT_3C = 256'h0, INIT_3D = 256'h0, INIT_3E = 256'h0, INIT_3F = 256'h0;
  parameter INIT_40 = 256'h0, INIT_41 = 256'h0, INIT_42 = 256'h0, INIT_43 = 256'h0, INIT_44 = 256'h0, INIT_45 = 256'h0, INIT_46 = 256'h0, INIT_47 = 256'h0, INIT_48 = 256'h0, INIT_49 = 256'h0, INIT_4A = 256'h0, INIT_4B = 256'h0, INIT_4C = 256'h0, INIT_4D = 256'h0, INIT_4E = 256'h0, INIT_4F = 256'h0;
  parameter INIT_50 = 256'h0, INIT_51 = 256'h0, INIT_52 = 256'h0, INIT_53 = 256'h0, INIT_54 = 256'h0, INIT_55 = 256'h0, INIT_56 = 256'h0, INIT_57 = 256'h0, INIT_58 = 256'h0, INIT_59 = 256'h0, INIT_5A = 256'h0, INIT_5B = 256'h0, INIT_5C = 256'h0, INIT_5D = 256'h0, INIT_5E = 256'h0, INIT_5F = 256'h0;
  parameter INIT_60 = 256'h0, INIT_61 = 256'h0, INIT_62 = 256'h0, INIT_63 = 256'h0, INIT_64 = 256'h0, INIT_65 = 256'h0, INIT_66 = 256'h0, INIT_67 = 256'h0, INIT_68 = 256'h0, INIT_69 = 256'h0, INIT_6A = 256'h0, INIT_6B = 256'h0, INIT_6C = 256'h0, INIT_6D = 256'h0, INIT_6E = 256'h0, INIT_6F = 256'h0;
  parameter INIT_70 = 256'h0, INIT_71 = 256'h0, INIT_72 = 256'h0, INIT_73 = 256'h0, INIT_74 = 256'h0, INIT_75 = 256'h0, INIT_76 = 256'h0, INIT_77 = 256'h0, INIT_78 = 256'h0, INIT_79 = 256'h0, INIT_7A = 256'h0, INIT_7B = 256'h0, INIT_7C = 256'h0, INIT_7D = 256'h0, INIT_7E = 256'h0, INIT_7F = 256'h0;
  reg [71:0] ram [0:511];
  reg [71:0] first = 0, q = 0;
  integer i;
  initial for (i = 0; i < 512; i = i + 1) ram[i] = 0;
  always @(posedge CLKBWRCLK)
    if (ENBWREN && WEBWE[0]) ram[ADDRBWRADDR[14:6]] <= {DIPBDIP, DIPADIP, DIBDI, DIADI};
  always @(posedge CLKARDCLK) begin
    if (ENARDEN) first <= ram[ADDRARDADDR[14:6]];
    if (RSTREGARSTREG) q <= 0; else if (REGCEAREGCE) q <= first;
  end
  assign {DOPBDOP, DOPADOP, DOBDO, DOADO} = DOA_REG ? q : first;
  assign ECCPARITY = 0, RDADDRECC = 0, CASCADEOUTA = 0, CASCADEOUTB = 0, DBITERR = 0, SBITERR = 0;
endmodule
