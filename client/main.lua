local config = require 'config.client'
local isDowned = false

-----------------------
------- Events --------
-----------------------

lib.onCache('vehicle', function(vehicle)
    setupVehicleMenu(vehicle ~= false)
end)


-----------------------
------ Functions ------
-----------------------

local function convert(tbl)
    local label = tostring(tbl.label or tbl.title or tbl.id or '')

    if tbl.items then
        local items = {}
        for _, v in pairs(tbl.items) do
            items[#items + 1] = convert(v)
        end

        lib.registerRadial({
            id = tbl.id .. 'Menu',
            items = items
        })

        return {
            id = tbl.id,
            label = label,
            icon = tbl.icon,
            menu = tbl.id .. 'Menu'
        }
    end

    local args = tbl.args or tbl.arg
    local action
    if tbl.event then
        action = function()
            if tbl.type == 'server' then
                TriggerServerEvent(tbl.event, args)
            elseif tbl.type == 'command' or tbl.type == 'qbcommand' then
                ExecuteCommand(tbl.event)
            else
                TriggerEvent(tbl.event, args)
            end
        end
    elseif tbl.serverEvent then
        action = function()
            TriggerServerEvent(tbl.serverEvent, args)
        end
    elseif tbl.action then
        action = function()
            local handler = tbl.action(args)
            if type(handler) == 'function' or getmetatable(handler)?.__call then
                handler()
            end
        end
    elseif tbl.command then
        action = function()
            ExecuteCommand(args and tbl.command .. ' ' .. args or tbl.command)
        end
    end

    return {
        id = tbl.id,
        label = label,
        icon = tbl.icon,
        onSelect = tbl.onSelect or function()
            if action then
                action()
            end
        end,
        keepOpen = tbl.keepOpen or tbl.shouldClose == false
    }
end

function setupVehicleMenu(isInVehicle)
    if isDowned then return end

    if isInVehicle then
        -- "Veículo" abre diretamente o vehcontrol (portas, janelas, extras, plotagens, assentos são gerenciados lá)
        lib.addRadialItem({
            id = 'vehicle',
            label = locale('options.vehicle'),
            icon = 'car',
            onSelect = function()
                TriggerEvent('vehcontrol:openExternal')
                lib.hideRadial()
            end,
        })
    else
        lib.removeRadialItem('vehicle')
    end

    -- Submenu "Ações" com virar veículo
    local actionsItems = {
        {
            id = 'action-flip',
            label = locale('options.flip'),
            icon = 'car-burst',
            onSelect = function()
                TriggerEvent('radialmenu:flipVehicle')
                lib.hideRadial()
            end,
        },
    }

    lib.registerRadial({
        id = 'actionsMenu',
        items = actionsItems,
    })

    lib.addRadialItem({
        id = 'actions',
        label = 'Ações',
        icon = 'hand',
        menu = 'actionsMenu',
    })
end

local function setupRadialMenu()
    if isDowned then return end

    setupVehicleMenu(cache.vehicle and true)

    for _, v in pairs(config.menuItems) do
        lib.addRadialItem(convert(v))
    end

    if config.gangItems[QBX.PlayerData.gang.name] then
        lib.addRadialItem(convert({
            id = 'gangInteractions',
            label = locale('general.gang_radial'),
            icon = 'skull-crossbones',
            items = config.gangItems[QBX.PlayerData.gang.name]
        }))
    end

    if not config.jobItems[QBX.PlayerData.job.name] or not QBX.PlayerData.job.onduty then
        return
    end

    lib.addRadialItem(convert({
        id = 'jobInteractions',
        label = locale('general.job_radial'),
        icon = 'briefcase',
        items = config.jobItems[QBX.PlayerData.job.name]
    }))
end

local function isPolice()
    return QBX.PlayerData.job.type == 'leo' and QBX.PlayerData.job.onduty
end

local function isEMS()
    return QBX.PlayerData.job.type == 'ems' and QBX.PlayerData.job.onduty
end

local function removeRadialMenu()
    lib.hideRadial()
    lib.removeRadialItem('vehicle')
    lib.removeRadialItem('actions')
    lib.removeRadialItem('gangInteractions')
    lib.removeRadialItem('jobInteractions')

    for _, item in pairs(config.menuItems) do
        lib.removeRadialItem(item.id)
    end
end

local function removeCharacterItems()
    lib.removeRadialItem('emergencybutton2')
    lib.removeRadialItem('gangInteractions')
    lib.removeRadialItem('jobInteractions')
    lib.disableRadial(false)
end

-- Events
RegisterNetEvent('radialmenu:client:deadradial', function(isDead)
    isDowned = isDead
    if isDead then
        local ispolice, isems = isPolice(), isEMS()
        if not ispolice and not isems then
            return lib.disableRadial(true)
        end
        removeRadialMenu()
        lib.addRadialItem({
            id = 'emergencybutton2',
            label = locale('options.emergency_button'),
            icon = 'circle-exclamation',
            onSelect = function()
                if ispolice then
                    TriggerEvent('police:client:SendPoliceEmergencyAlert')
                elseif isems then
                    TriggerServerEvent('hospital:server:emergencyAlert')
                end
                lib.hideRadial()
            end
        })
    else
        removeCharacterItems()
        if QBX.PlayerData.job then setupRadialMenu() end
    end
end)

RegisterNetEvent('radialmenu:client:ChangeSeat', function(id, label)
    local isSeatFree = IsVehicleSeatFree(cache.vehicle, id - 2)
    local speed = GetEntitySpeed(cache.vehicle)
    local hasHarness = exports.qbx_seatbelt:HasHarness()
    if hasHarness then
        return exports.qbx_core:Notify(locale('error.race_harness_on'), 'error')
    end

    if not isSeatFree then
        return exports.qbx_core:Notify(locale('error.seat_occupied'), 'error')
    end

    local kmh = speed * 3.6

    if kmh > 100.0 then
        return exports.qbx_core:Notify(locale('error.vehicle_driving_fast'), 'error')
    end

    SetPedIntoVehicle(cache.ped, cache.vehicle, id - 2)
    exports.qbx_core:Notify(locale('info.switched_seats', label))
end)

RegisterNetEvent('qb-radialmenu:trunk:client:Door', function(plate, door, open, vehicleNetId)
    local vehicle = vehicleNetId and NetworkGetEntityFromNetworkId(vehicleNetId) or cache.vehicle
    if not vehicle then
        return
    end

    local pl = qbx.getVehiclePlate(vehicle)
    if pl ~= plate then
        return
    end

    if open then
        SetVehicleDoorOpen(vehicle, door, false, false)
    else
        SetVehicleDoorShut(vehicle, door, false)
    end
end)

RegisterNetEvent('qb-radialmenu:client:noPlayers', function()
    exports.qbx_core:Notify(locale('error.no_people_nearby'), 'error', 2500)
end)

---Doors moved by a client that does not own the vehicle fall back for everyone else.
---@param vehicle number
---@param door number
---@param open boolean
function SetVehicleDoor(vehicle, door, open)
    if not NetworkHasControlOfEntity(vehicle) then
        TriggerServerEvent('qb-radialmenu:trunk:server:Door', open, qbx.getVehiclePlate(vehicle), door)
    elseif open then
        SetVehicleDoorOpen(vehicle, door, false, false)
    else
        SetVehicleDoorShut(vehicle, door, false)
    end
end

RegisterNetEvent('qb-radialmenu:client:openDoor', function(id)
    local door = id
    local coords = GetEntityCoords(cache.ped)
    local closestVehicle = cache.vehicle or lib.getClosestVehicle(coords, 5.0, false)
    if closestVehicle and closestVehicle ~= 0 then
        SetVehicleDoor(closestVehicle, door, GetVehicleDoorAngleRatio(closestVehicle, door) <= 0.0)
    else
        exports.qbx_core:Notify(locale('error.no_vehicle_found'), 'error', 2500)
    end
end)

RegisterNetEvent('qbx_radialmenu:client:toggleWindows', function(id)
    local window = id
    local vehicle = cache.vehicle

    if vehicle ~= false then
        if IsVehicleWindowIntact(vehicle, window) then
            RollDownWindow(vehicle, window)
        else
            RollUpWindow(vehicle, window)
        end
    else
        exports.qbx_core:Notify(locale('error.no_vehicle_found'), 'error', 2500)
    end
end)

-- NOTA: Extras e Plotagens agora são gerenciados pelo mri_Qvehcontrol
-- Os handlers abaixo foram removidos pois o vehcontrol já cuida dessas funcionalidades
-- via sua NUI (ExtrasPanel e LiveriesPanel).

RegisterNetEvent('radialmenu:flipVehicle', function()
    if GetResourceState('qbx_smallresources') ~= 'started' then return end
    exports.qbx_smallresources:FlipVehicle()
end)

AddEventHandler('onResourceStart', function(resource)
    if cache.resource ~= resource then
        return
    end
    if LocalPlayer.state.isLoggedIn then
        setupRadialMenu()
    end
end)

-- Sets the metadata when the player spawns
AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    isDowned = false
    removeCharacterItems()
    setupRadialMenu()
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    lib.removeRadialItem('jobInteractions')
    setupRadialMenu()
end)

RegisterNetEvent('QBCore:Client:SetDuty', function(onDuty)
    lib.removeRadialItem('jobInteractions')
    if onDuty and not isDowned and config.jobItems[QBX.PlayerData.job.name] then
        lib.addRadialItem(convert({
            id = 'jobInteractions',
            label = locale('general.job_radial'),
            icon = 'briefcase',
            items = config.jobItems[QBX.PlayerData.job.name]
        }))
    end
end)

RegisterNetEvent('QBCore:Client:OnGangUpdate', function(gang)
    lib.removeRadialItem('gangInteractions')
    if not isDowned and config.gangItems[gang.name] and next(config.gangItems[gang.name]) then
        lib.addRadialItem(convert({
            id = 'gangInteractions',
            label = locale('general.gang_radial'),
            icon = 'skull-crossbones',
            items = config.gangItems[gang.name]
        }))
    end
end)

local function createQBExport(name, cb)
    AddEventHandler(('__cfx_export_qb-radialmenu_%s'):format(name), function(setCB)
        setCB(cb)
    end)
end

local function addOption(data, id)
    data.id = data.id or id and id
    lib.addRadialItem(convert(data))
    return data.id
end

exports('AddOption', addOption)
createQBExport('AddOption', addOption)

local function removeOption(id)
    lib.removeRadialItem(id)
end

exports('RemoveOption', removeOption)
createQBExport('RemoveOption', removeOption)
