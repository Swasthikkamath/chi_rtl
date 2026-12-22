class c_5186_1;
    bit signed [63:0] ioMemoryPageStartingAddress[] = '{};
    rand bit signed [63:0] localAddress; // rand_mode = ON 

    constraint WITH_CONSTRAINT_this    // (constraint_mode = ON) (../../src/hvlTop/chiTest/chiBaseTest.sv:183)
    {
       1'b0;
    }
endclass

program p_5186_1;
    c_5186_1 obj;
    string randState;

    initial
        begin
            obj = new;
            randState = "01z0zx0x1zx001zzx0zzz11zxzzz0x00zxxxzxzzxzxzxxzxxzxzzxzzxxxxzxzx";
            obj.set_randstate(randState);
            obj.randomize();
        end
endprogram
