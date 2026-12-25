.text
.global run_on_stack
.type run_on_stack, @function
run_on_stack:
    push %r12
    mov %rsp, %r12
    mov %rsi, %rsp
    call *%rdi
    mov %r12, %rsp
    pop %r12
    ret
.size run_on_stack, .-run_on_stack
.section .note.GNU-stack,"",@progbits
