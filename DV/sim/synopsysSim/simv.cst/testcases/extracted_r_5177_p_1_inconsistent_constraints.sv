class c_5177_1;
    bit signed [63:0] ioMemoryPageStartingAddress[] = '{};
    rand bit signed [63:0] localAddress; // rand_mode = ON 

    constraint WITH_CONSTRAINT_this    // (constraint_mode = ON) (../../src/hvlTop/chiTest/chiBaseTest.sv:183)
    {
       1'b0;
    }
endclass

program p_5177_1;
    c_5177_1 obj;
    string randState;

    initial
        begin
            obj = new;
            randState = "zz0z1xz100zzx0zxx00zzxzz0z010zxzxxzxxzxzzxzzxxxxzxzxxxzzxxxzxxxx";
            obj.set_randstate(randState);
            obj.randomize();
        end
endprogram
