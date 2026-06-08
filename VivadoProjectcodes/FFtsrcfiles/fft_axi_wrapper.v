`ifndef _FFT_AXI_WRAPPER_V_
`define _FFT_AXI_WRAPPER_V_
 
`default_nettype none
`timescale 1ns/1ps
 
`include "fft.v"
 
// ============================================================================
// fft_axi_wrapper.v
//
// AXI4-Stream wrapper around the radix-2^2 SDF 1024-point FFT core, now with
// BUILT-IN FRAME SYNCHRONIZATION on the input (tvalid/tlast), like the Xilinx
// FFT IP. No external gate needed: feed it an AXI-Stream where tlast marks the
// last sample of each 1024-sample frame, and the wrapper aligns the FFT window
// to the frame boundary automatically.
//
// Input  (Slave):  s_axis_data_tdata[31:0] = {im[15:0], re[15:0]}
//                  s_axis_data_tvalid       = beat valid
//                  s_axis_data_tlast        = last sample of the frame
// Output (Master): m_axis_data_tdata[31:0] = {im[15:0], re[15:0]}
//                  m_axis_data_tuser[9:0]  = bin number
//                  m_axis_data_tvalid / m_axis_data_tlast
//
// FRAME SYNC (FRAME_SYNC = 1, default):
//   The wrapper holds the core's en low until the first input tlast is seen,
//   then starts exactly on the next valid sample (= sample 0 of a frame) and
//   stays running. Until aligned, the core is fed zeros so its delay lines stay
//   clean. This removes the arbitrary bin shift you get when feeding the bare
//   core from a free-running source whose start is not frame-aligned.
//
//   Set FRAME_SYNC = 0 to bypass (legacy behaviour: en follows tvalid raw).
//
// NATURAL_ORDER = 1 : output in natural order (beat m == bin m) via reorder buf.
// NATURAL_ORDER = 0 : bit-reversed sequence, tuser carries the true bin.
//
// GAP-FREE INPUT still required within a frame: tvalid must stay high for the
// 1024 contiguous samples of a frame.
// ============================================================================
 
module fft_axi_wrapper #(
    parameter N             = 1024,
    parameter INPUT_WIDTH   = 16,
    parameter TWIDDLE_WIDTH = 18,
    parameter OUTPUT_WIDTH  = 32,
    parameter NATURAL_ORDER = 1,
    parameter FRAME_SYNC    = 1       // 1 = align to tlast frames (IP-like)
) (
    input  wire        aclk,
    input  wire        aresetn,
 
    input  wire [31:0] s_axis_data_tdata,
    input  wire        s_axis_data_tvalid,
    output wire        s_axis_data_tready,
    input  wire        s_axis_data_tlast,
 
    output wire [31:0] m_axis_data_tdata,
    output wire [9:0]  m_axis_data_tuser,
    output wire        m_axis_data_tvalid,
    output wire        m_axis_data_tlast
);
 
    localparam OUT_TRUNC = OUTPUT_WIDTH - 16;
 
    assign s_axis_data_tready = 1'b1;   // no backpressure
 
    // ?? Frame-sync front-end ??????????????????????????????????????????????????
    // Produces a frame-aligned (en, data) pair for the core.
    //   - en rises on the first valid sample AFTER the first tlast (= sample 0)
    //   - before alignment, data is forced to 0 so the delay lines stay clean
    //   - input stream is delayed one cycle so data lines up with the aligned en
    wire        sync_en;
    wire [31:0] sync_data;
 
    generate
    if (FRAME_SYNC == 1) begin : g_sync
        reg        seen_last = 1'b0;
        reg        valid_d   = 1'b0;
        reg [31:0] data_d    = 32'd0;
 
        always @(posedge aclk) begin
            if (~aresetn) begin
                seen_last <= 1'b0;
                valid_d   <= 1'b0;
                data_d    <= 32'd0;
            end else begin
                data_d <= s_axis_data_tdata;          // 1-cycle delayed stream
                if (s_axis_data_tvalid & s_axis_data_tlast)
                    seen_last <= 1'b1;                // latch first frame boundary
                valid_d <= s_axis_data_tvalid & seen_last;
            end
        end
 
        assign sync_en   = valid_d;
        assign sync_data = valid_d ? data_d : 32'd0;  // zeros until aligned
    end
    else begin : g_nosync
        assign sync_en   = s_axis_data_tvalid;
        assign sync_data = s_axis_data_tdata;
    end
    endgenerate
 
    // ?? Input unpack ??????????????????????????????????????????????????????????
    wire signed [INPUT_WIDTH-1:0] fft_re_in = $signed(sync_data[15:0]);
    wire signed [INPUT_WIDTH-1:0] fft_im_in = $signed(sync_data[31:16]);
 
    // ?? FFT core ????????????????????????????????????????????????????????????????
    wire                           core_valid;
    wire [$clog2(N)-1:0]           core_bin;
    wire signed [OUTPUT_WIDTH-1:0] core_re;
    wire signed [OUTPUT_WIDTH-1:0] core_im;
 
    fft #(
        .N             (N             ),
        .INPUT_WIDTH   (INPUT_WIDTH   ),
        .TWIDDLE_WIDTH (TWIDDLE_WIDTH ),
        .OUTPUT_WIDTH  (OUTPUT_WIDTH  )
    ) fft_core (
        .clk        (aclk      ),
        .arst_n     (aresetn   ),
        .en         (sync_en   ),
        .valid      (core_valid),
        .data_ctr_o (core_bin  ),
        .data_re_i  (fft_re_in ),
        .data_im_i  (fft_im_in ),
        .data_re_o  (core_re   ),
        .data_im_o  (core_im   )
    );
 
    // ?? Truncate to 16-bit, pack {im, re} ?????????????????????????????????????
    wire signed [15:0] core_re16 = core_re[OUTPUT_WIDTH-1 -: 16];
    wire signed [15:0] core_im16 = core_im[OUTPUT_WIDTH-1 -: 16];
    wire [31:0]        core_data = {core_im16, core_re16};
 
    // ?? Output stage: bit-reversed pass-through OR natural-order reorder ??????
    generate
    if (NATURAL_ORDER == 0) begin : g_bitrev
        assign m_axis_data_tdata  = core_data;
        assign m_axis_data_tuser  = core_bin;
        assign m_axis_data_tvalid = core_valid;
        assign m_axis_data_tlast  = core_valid & (&core_bin);
    end
    else begin : g_natural
        wire        no_valid;
        wire [31:0] no_data;
        wire [9:0]  no_bin;
        wire        no_last;
 
        fft_reorder #(
            .N  (N  ),
            .DW (32 )
        ) reorder (
            .clk      (aclk      ),
            .rst_n    (aresetn   ),
            .in_valid (core_valid),
            .in_data  (core_data ),
            .in_bin   (core_bin  ),
            .out_valid(no_valid  ),
            .out_data (no_data   ),
            .out_bin  (no_bin    ),
            .out_last (no_last   )
        );
 
        assign m_axis_data_tdata  = no_data;
        assign m_axis_data_tuser  = no_bin;
        assign m_axis_data_tvalid = no_valid;
        assign m_axis_data_tlast  = no_last;
    end
    endgenerate
 
endmodule
 
 
// ============================================================================
// fft_reorder  (in-file module) - ping-pong natural-order reorder buffer.
// (unchanged from the verified version)
// ============================================================================
module fft_reorder #(
    parameter N  = 1024,
    parameter DW = 32
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  in_valid,
    input  wire [DW-1:0]         in_data,
    input  wire [$clog2(N)-1:0]  in_bin,
    output wire                  out_valid,
    output wire [DW-1:0]         out_data,
    output wire [$clog2(N)-1:0]  out_bin,
    output wire                  out_last
);
    localparam B = $clog2(N);
 
    reg [B-1:0] wr_cnt   = {B{1'b0}};
    reg         wr_bank  = 1'b0;
    reg         pending0 = 1'b0;
    reg         pending1 = 1'b0;
 
    reg         rd_active = 1'b0;
    reg         rd_bank   = 1'b0;
    reg         rd_next   = 1'b0;
    reg [B-1:0] rd_cnt    = {B{1'b0}};
 
    wire start_read   = ((rd_next == 1'b0) && pending0) ||
                        ((rd_next == 1'b1) && pending1);
    wire rd_last_beat = rd_active && (rd_cnt == N-1);
 
    always @(posedge clk) begin
        if (~rst_n) begin
            wr_cnt    <= {B{1'b0}};
            wr_bank   <= 1'b0;
            pending0  <= 1'b0;
            pending1  <= 1'b0;
            rd_active <= 1'b0;
            rd_bank   <= 1'b0;
            rd_next   <= 1'b0;
            rd_cnt    <= {B{1'b0}};
        end else begin
            if (in_valid) begin
                if (wr_cnt == N-1) begin
                    wr_cnt  <= {B{1'b0}};
                    wr_bank <= ~wr_bank;
                    if (wr_bank == 1'b0) pending0 <= 1'b1;
                    else                 pending1 <= 1'b1;
                end else begin
                    wr_cnt <= wr_cnt + 1'b1;
                end
            end
 
            if (!rd_active) begin
                if (start_read) begin
                    rd_active <= 1'b1;
                    rd_bank   <= rd_next;
                    rd_cnt    <= {B{1'b0}};
                end
            end else begin
                if (rd_cnt == N-1) begin
                    rd_active <= 1'b0;
                    rd_next   <= ~rd_next;
                    if (rd_bank == 1'b0) pending0 <= 1'b0;
                    else                 pending1 <= 1'b0;
                    rd_cnt    <= {B{1'b0}};
                end else begin
                    rd_cnt <= rd_cnt + 1'b1;
                end
            end
        end
    end
 
    wire [DW-1:0] q0, q1;
 
    ram #(.WIDTH(DW), .SIZE(N)) bank0 (
        .rdclk  (clk),
        .rden   (rd_active & (rd_bank == 1'b0)),
        .rdaddr (rd_cnt),
        .rddata (q0),
        .wrclk  (clk),
        .wren   (in_valid & (wr_bank == 1'b0)),
        .wraddr (in_bin),
        .wrdata (in_data)
    );
 
    ram #(.WIDTH(DW), .SIZE(N)) bank1 (
        .rdclk  (clk),
        .rden   (rd_active & (rd_bank == 1'b1)),
        .rdaddr (rd_cnt),
        .rddata (q1),
        .wrclk  (clk),
        .wren   (in_valid & (wr_bank == 1'b1)),
        .wraddr (in_bin),
        .wrdata (in_data)
    );
 
    reg         rd_active_d = 1'b0;
    reg         rd_bank_d   = 1'b0;
    reg [B-1:0] rd_cnt_d    = {B{1'b0}};
    reg         rd_last_d   = 1'b0;
    always @(posedge clk) begin
        if (~rst_n) begin
            rd_active_d <= 1'b0;
            rd_bank_d   <= 1'b0;
            rd_cnt_d    <= {B{1'b0}};
            rd_last_d   <= 1'b0;
        end else begin
            rd_active_d <= rd_active;
            rd_bank_d   <= rd_bank;
            rd_cnt_d    <= rd_cnt;
            rd_last_d   <= rd_last_beat;
        end
    end
 
    assign out_data  = rd_bank_d ? q1 : q0;
    assign out_valid = rd_active_d;
    assign out_bin   = rd_cnt_d;
    assign out_last  = rd_last_d;
 
endmodule
`endif