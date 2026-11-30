
// El proxy es el único punto de entrada publicado por Docker Compose.
// Las rutas relativas mantienen REST y WebSocket en el mismo origen.
const API_URL = window.CAMPUSBITE_API_URL || "";
const WS_URL = window.CAMPUSBITE_WS_URL ||
    `${window.location.protocol === "https:" ? "wss:" : "ws:"}//${window.location.host}`;

// 1. Precios de los productos
const PRECIO_CAFE = 1.50;
const PRECIO_SANDWICH = 2.75;

// 2. Elementos de la interfaz
const cantidadCafe = document.getElementById("cantidadCafe");
const cantidadSandwich = document.getElementById("cantidadSandwich");
const totalPedido = document.getElementById("totalPedido");
const btnRealizarPedido = document.getElementById("btnRealizarPedido");

const estudianteId = document.getElementById("estudianteId");
const observaciones = document.getElementById("observaciones");
const pedidoId = document.getElementById("pedidoId");
const estadoPedido = document.getElementById("estadoPedido");
const conexion = document.getElementById("conexion");
const mensajeNotificacion = document.getElementById("mensajeNotificacion");
const historialNotificaciones = document.getElementById("historialNotificaciones");
const buscarPedidoId = document.getElementById("buscarPedidoId");
const btnBuscarPedido = document.getElementById("btnBuscarPedido");

let socket = null;
let enviando = false;
let intentosReconexion = 0;
let temporizadorReconexion = null;
let pedidoConectado = null;
// Identificadores de eventos que ya aparecen en el historial
const eventosRegistrados = new Set();

// 3. Calcular el total del pedido
function calcularTotal() {
    const cafe = Number(cantidadCafe.value);
    const sandwich = Number(cantidadSandwich.value);

    const cantidadesValidas =
        Number.isInteger(cafe) &&
        Number.isInteger(sandwich) &&
        cafe >= 0 && cafe <= 20 &&
        sandwich >= 0 && sandwich <= 20;

    const total = cantidadesValidas
        ? cafe * PRECIO_CAFE + sandwich * PRECIO_SANDWICH
        : 0;

    totalPedido.textContent = `$${total.toFixed(2)}`;

    btnRealizarPedido.disabled =
        enviando || !cantidadesValidas || (cafe + sandwich === 0);
}


function agregarAlHistorial(datos) {

    // Identificar un evento por pedido, estado y fecha
    const identificadorEvento = [
        datos.pedido_id,
        datos.estado,
        datos.fecha
    ].join("|");

    // Evitar mostrar el mismo evento dos veces
    if (eventosRegistrados.has(identificadorEvento)) {
        return;
    }

    eventosRegistrados.add(identificadorEvento);

    // Eliminar el mensaje inicial
    const mensajeVacio = historialNotificaciones.querySelector(
        ".historial-vacio"
    );

    if (mensajeVacio) {
        mensajeVacio.remove();
    }

    // Crear el elemento del historial
    const elemento = document.createElement("li");
    elemento.className = "historial-item";

    // Título del estado
    const titulo = document.createElement("strong");
    titulo.textContent = datos.estado;

    // Descripción de la notificación
    const descripcion = document.createElement("p");
    descripcion.textContent = datos.mensaje;

    // Fecha del evento
    const fecha = document.createElement("small");

    if (datos.fecha) {
        const fechaEvento = new Date(datos.fecha);

        fecha.textContent = Number.isNaN(fechaEvento.getTime())
            ? ""
            : fechaEvento.toLocaleString("es-EC");
    }

    elemento.appendChild(titulo);
    elemento.appendChild(descripcion);
    elemento.appendChild(fecha);

    // Añadir el mensaje recibido
    historialNotificaciones.appendChild(elemento);
}




function conectarWebSocket(id, esReconexion = false) {

    // Cancelar reconexiones pendientes
    if (temporizadorReconexion !== null) {
        clearTimeout(temporizadorReconexion);
        temporizadorReconexion = null;
    }

    if (!esReconexion) {
        intentosReconexion = 0;
    }

    pedidoConectado = id;

    // Cerrar conexión anterior si existe
    if (socket !== null) {
        socket.close();
    }

    const nuevaConexion = new WebSocket(
        `${WS_URL}/ws/pedidos/${id}`
    );

    socket = nuevaConexion;
    conexion.textContent = "Conectando WebSocket...";

    // 1. Conexión exitosa
    nuevaConexion.onopen = function() {

        if (socket !== nuevaConexion) return;

        intentosReconexion = 0;
        conexion.textContent = "WebSocket conectado";

        console.log("WebSocket conectado al pedido:", id);
    };

    // 2. Recibir notificaciones
    nuevaConexion.onmessage = function(event) {

        if (socket !== nuevaConexion) return;

        try {
            const datos = JSON.parse(event.data);

            if (datos.pedido_id !== id) return;

            estadoPedido.textContent = datos.estado;
            mensajeNotificacion.textContent = datos.mensaje;

            // Registrar notificación en el historial
            agregarAlHistorial(datos);

        } catch (error) {
            console.error(
                "Error al procesar notificación:",
                error
            );
        }
    };

    // 3. Detectar desconexión
    nuevaConexion.onclose = function() {

        if (socket !== nuevaConexion) return;
        if (pedidoConectado !== id) return;

        conexion.textContent = "WebSocket desconectado";

        // Intentar reconectar hasta 5 veces
        if (intentosReconexion < 5) {

            intentosReconexion++;

            conexion.textContent =
                `Reconectando... Intento ${intentosReconexion}/5`;

            temporizadorReconexion = setTimeout(() => {
                temporizadorReconexion = null;

                if (pedidoConectado === id &&
                    socket === nuevaConexion) {
                    conectarWebSocket(id, true);
                }

            }, 2000);

        } else {

            conexion.textContent =
                "Sin conexión. Consulta nuevamente tu pedido.";

            console.warn(
                "Se alcanzó el máximo de reconexiones."
            );
        }
    };

    // 4. Detectar errores
    nuevaConexion.onerror = function() {

        if (socket !== nuevaConexion) return;

        console.error("Error de conexión WebSocket");
    };
}




async function consultarPedido() {

    const id = buscarPedidoId.value.trim();

    const formatoUUID =
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    if (!formatoUUID.test(id)) {
        alert("Ingresa un identificador UUID válido.");
        return;
    }

    btnBuscarPedido.disabled = true;
    btnBuscarPedido.textContent = "Consultando...";

    try {
        const respuesta = await fetch(
            `${API_URL}/pedidos/${id}`
        );

        const datos = await respuesta.json();

        if (!respuesta.ok) {
            throw new Error(
                datos.error?.mensaje ||
                "No se encontró el pedido."
            );
        }

        // Limpiar la información del pedido anterior
        historialNotificaciones.innerHTML = `
            <li class="historial-vacio">
                Todavía no hay notificaciones.
            </li>
        `;

        eventosRegistrados.clear();

        // Mostrar la información recuperada desde REST
        pedidoId.textContent = datos.pedido_id;
        estadoPedido.textContent = datos.estado;

        mensajeNotificacion.textContent =
            `Estado actual: ${datos.estado}`;

        // Conectar WebSocket para recibir futuras actualizaciones
        conectarWebSocket(datos.pedido_id);

    } catch (error) {
        alert("Error al consultar el pedido: " + error.message);
    } finally {
        btnBuscarPedido.disabled = false;
        btnBuscarPedido.textContent = "Consultar pedido";
    }
}



// 5. Crear el pedido utilizando REST
async function realizarPedido() {

    if (enviando || btnRealizarPedido.disabled) {
        return;
    }

    const estudiante = estudianteId.value.trim();
    const cafe = Number(cantidadCafe.value);
    const sandwich = Number(cantidadSandwich.value);

    if (!estudiante || estudiante.length > 50) {
        alert("Ingresa un identificador de estudiante válido.");
        return;
    }

    if (observaciones.value.length > 300) {
        alert("Las observaciones no pueden superar 300 caracteres.");
        return;
    }

    const items = [];

    if (cafe > 0) {
        items.push({
            producto_id: "CAF-001",
            cantidad: cafe
        });
    }

    if (sandwich > 0) {
        items.push({
            producto_id: "SAN-001",
            cantidad: sandwich
        });
    }

    const datosPedido = {
        estudiante_id: estudiante,
        items: items,
        observaciones: observaciones.value.trim()
    };

    // Clave única para evitar duplicados por reenvío accidental
    const claveIdempotencia = crypto.randomUUID();

    enviando = true;
    calcularTotal();

    btnRealizarPedido.textContent = "Registrando pedido...";
    mensajeNotificacion.textContent = "Enviando pedido a REST...";

    try {
        const respuesta = await fetch(`${API_URL}/pedidos`, {
            method: "POST",
            headers: {
                "Content-Type": "application/json",
                "Idempotency-Key": claveIdempotencia
            },
            body: JSON.stringify(datosPedido)
        });

        const datos = await respuesta.json();

        if (!respuesta.ok) {
            const mensajeError =
                datos.error?.mensaje || "No se pudo crear el pedido.";

            throw new Error(mensajeError);
        }

        // Limpiar las notificaciones del pedido anterior
        historialNotificaciones.innerHTML = `
            <li class="historial-vacio">
                Todavía no hay notificaciones.
            </li>
        `;

        eventosRegistrados.clear();


        // Mostrar el pedido registrado
        pedidoId.textContent = datos.pedido_id;
        estadoPedido.textContent = datos.estado;
        mensajeNotificacion.textContent =
            "Pedido registrado. Esperando actualizaciones...";

        // Conectar automáticamente las notificaciones
        conectarWebSocket(datos.pedido_id);

        console.log("Pedido creado:", datos);

    } catch (error) {
        console.error("Error al crear el pedido:", error);

        mensajeNotificacion.textContent =
            "No se pudo confirmar el registro: " + error.message;

        // Si se pierde la respuesta de REST, no debemos
        // asumir que el pedido no fue creado.
    } finally {
        enviando = false;
        btnRealizarPedido.textContent = "Realizar pedido";
        calcularTotal();
    }
}


// 6. Eventos de la interfaz
cantidadCafe.addEventListener("input", calcularTotal);
cantidadSandwich.addEventListener("input", calcularTotal);

btnRealizarPedido.addEventListener("click", realizarPedido);

// Calcular el total inicial
calcularTotal();

btnBuscarPedido.addEventListener("click", consultarPedido);
