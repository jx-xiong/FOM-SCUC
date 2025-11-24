# HPRUC.jl: Optimization Package for Security-Constrained Unit Commitment
# Copyright (C) 2020, UChicago Argonne, LLC. All rights reserved.
# Released under the modified BSD license. See COPYING.md for more details.

using HPRLP
using PyCall
using Gurobi

include("../../../../heuristic.jl")
using .MyModule: heuristic

use_gurobi = true

function hpr_heuristic(
    model::JuMP.Model,
    use_heuristic::Bool = false,
    fp::Bool = false,
)
    read_time = 0.0
    fom_time = 0.0
    presolve_time = 0.0    
    fixing_time = 0.0
    tmp_read_time = 0.0
    fixed_vars = []

    instance = model[:instance]

    use_scale = model[:instance].scenarios[1].use_scale
    use_fom = model[:fom]

    params = HPRLP.HPRLP_parameters()
    params.time_limit = 100
    params.max_iter = 100000
    params.stoptol = 1e-4
    params.device_number = 0
    params.use_gpu = true
    params.warm_up = false
    params.use_Ruiz_scaling = ~use_scale
    println("ruiz:", params.use_Ruiz_scaling)

    flag = true

    read_time += @elapsed begin
        write_to_file(model, "fixed.mps")
py"""
import gurobipy as gp
import time 
m = gp.read("fixed.mps")
m.setParam("Threads", 4)
start_time = time.time()
m.setParam("Presolve", 1)
m = m.presolve()
presolve_time = time.time() - start_time
m.write("fixed_presolved.mps")
"""
end
    read_time -= py"presolve_time"
    presolve_time += py"presolve_time"
    
    presolve = false
    x_I, I_Idx, converge, presolve_time_tmp, read_time_tmp, fom_time_tmp = heuristic("fixed_presolved", presolve, ".", false; verbose=false, fp=fp)
    presolve_time += presolve_time_tmp
    read_time += read_time_tmp
    fom_time += fom_time_tmp

    read_time += @elapsed begin
        model_tmp = read_from_file("fixed_presolved.mps")
        variable_names = name.(all_variables(model_tmp))
    end
    @info "number of fixed variables: ", length(I_Idx)
    @info "number of binary variables:", length(filter(v -> JuMP.is_binary(v), all_variables(model)))

    fixing_time += @elapsed begin
        for (i, idx) in enumerate(I_Idx)
            var_name = variable_names[idx]
            val = x_I[i]
            var = variable_by_name(model, var_name)
            if var !== nothing
                if converge
                    JuMP.fix(var, Int(val), force=true)
                    push!(fixed_vars, var)
                else
                    set_start_value(var, val)
                end
            end
        end
    end

    JuMP.optimize!(model)
    milp_time = solve_time(model)
    return presolve_time, fom_time, milp_time, fixing_time, read_time, fixed_vars
end


function optimize!(model::JuMP.Model, method::HprTF.Method; use_heuristic::Bool=false, fp::Bool=false)
    if !occursin("Gurobi", JuMP.solver_name(model))
        method.two_phase_gap = false
    end
    function set_gap(gap)
        if occursin("HiGHS", JuMP.solver_name(model))
            JuMP.set_optimizer_attribute(model, "mip_rel_gap", gap)
        else
            JuMP.set_optimizer_attribute(model, "MIPGap", gap)
        end
        @info @sprintf("MIP gap tolerance set to %f", gap)
    end
    initial_time = time()
    large_gap = false
    has_transmission = false
    for sc in model[:instance].scenarios
        if length(sc.isf) > 0
            has_transmission = true
        end
        if has_transmission && method.two_phase_gap
            set_gap(1e-2)
            large_gap = true
        else
            set_gap(method.gap_limit)
            large_gap = false
        end
    end
    presolve_time_total = 0.0
    fom_time_total = 0.0
    milp_time_total = 0.0
    fixing_time_total = 0.0
    read_time_total = 0.0
    tf_time_total = 0.0
    while true
        time_elapsed = time() - initial_time
        time_remaining = method.time_limit - time_elapsed
        if time_remaining < 0
            @info "Time limit exceeded"
            break
        end
        @info @sprintf(
            "Setting MILP time limit to %.2f seconds",
            time_remaining
        )
        JuMP.set_time_limit_sec(model, time_remaining + read_time_total)
        @info "Solving MILP..."
        presolve_time, fom_time, milp_time, fixing_time, read_time, fixed_vars = HPRUC.hpr_heuristic(model, use_heuristic, fp)
        read_time_total += read_time
        presolve_time_total += presolve_time
        fom_time_total += fom_time
        milp_time_total += milp_time
        fixing_time_total += fixing_time

        has_transmission || break

        @info "Verifying transmission limits..."

        tf_time_total += @elapsed begin
        time_screening = @elapsed begin
            violations = []
            for sc in model[:instance].scenarios
                push!(
                    violations,
                    _find_violations(
                        model,
                        sc,
                        max_per_line = method.max_violations_per_line,
                        max_per_period = method.max_violations_per_period,
                    ),
                )
            end
        end
        @info @sprintf(
            "Verified transmission limits in %.2f seconds",
            time_screening
        )

        violations_found = false
        for v in violations
            if !isempty(v)
                violations_found = true
            end
        end
        end

        if violations_found
            tf_time_total += @elapsed begin
            @info "Enforcing $(length(violations)) scenarios with violations..."
            for (i, v) in enumerate(violations)
                _enforce_transmission(model, v, model[:instance].scenarios[i])
            end
            end
        else
            @info "No violations found"
            break
        end

        fixing_time_total += @elapsed begin
            for var in fixed_vars
                if is_fixed(var)
                    JuMP.unfix(var)
                end
            end
        end

    end
    return presolve_time_total, fom_time_total, milp_time_total, fixing_time_total, read_time_total, tf_time_total
end
