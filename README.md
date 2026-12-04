# Laboratorio V1: VPN IPsec IKEv2 entre routers Cisco

**Video de la demostración:** https://youtu.be/y_hgTm8XVgc

**Autor:** Aaron Hernandez - 2025-0800

## Propósito

Una empresa que usa solo routers Cisco necesita cifrar la comunicación entre sus dos sedes. Este laboratorio implementa una VPN IPsec con IKEv2 y una interfaz de túnel virtual (VTI) entre SEDE1 y SEDE2, con un ISP en el medio que no conoce las redes privadas. El laboratorio se montó en PNETLab con imágenes Cisco IOL.

## Objetivos y evidencias

| Objetivo | Qué se implementó | Evidencia |
|---|---|---|
| Direccionamiento y conectividad base | IP en base a la matrícula 20250800, hostnames con la matrícula y topología con nombre y matrícula | [Topología](imagenes/01-topologia.png), [Direccionamiento](imagenes/02-direccionamiento.png) |
| Base de Internet | Rutas por defecto y NAT en ambas sedes, DHCP en la LAN de usuarios, VLAN 10 con port-security en SW1, ISP sin rutas a las redes privadas | [DHCP e Internet](imagenes/03-dhcp-internet.png), [NAT en ambas sedes y rutas del ISP](imagenes/04-nat-isp.png), [VLAN y port-security](imagenes/05-vlan-portsecurity.png) |
| IKEv2 con interfaz virtual | Proposal, policy, keyring y profile con la llave `Itla0800`, y VTI en Tunnel0 | [Configuración](imagenes/06-ikev2-config.png), [SA](imagenes/07-ikev2-sa.png) |
| Dependencia del túnel | El servidor solo es alcanzable con Tunnel0 activo | [Traceroute y falla](imagenes/08-dependencia-tunel.png) |
| Prueba de cifrado | Captura en el ISP: ICMP en claro hacia Internet frente a ESP entre sedes | [Wireshark](imagenes/09-cifrado-wireshark.png) |
| Repositorio | README, un archivo de configuración por equipo de red, imágenes y script | Este repositorio |

## Topología

```mermaid
flowchart LR
    subgraph S1["Sede 1 - usuarios"]
        PC1["PC1<br/>VPCS<br/>DHCP 10.8.25.11/24"]
        SW1["SW1-20250800<br/>VLAN 10"]
        R1["SEDE1-20250800<br/>Tunnel0 172.16.8.1/30"]
    end

    subgraph ISPNET["Proveedor"]
        ISP["ISP-20250800"]
    end

    subgraph S2["Sede 2 - servidor"]
        R2["SEDE2-20250800<br/>Tunnel0 172.16.8.2/30"]
        SRV["SRV<br/>Ubuntu Server<br/>10.8.26.10/24"]
    end

    CLOUD(("Cloud0<br/>Internet"))

    PC1 ---|"eth0 / e0/1"| SW1
    SW1 ---|"e0/0 / e0/0<br/>10.8.25.0/24"| R1
    R1 ---|"e0/1 200.25.8.2 / e0/0 200.25.8.1"| ISP
    ISP ---|"e0/1 200.25.8.5 / e0/1 200.25.8.6"| R2
    R2 ---|"e0/0 10.8.26.1 / eth0<br/>10.8.26.0/24"| SRV
    ISP ---|"e0/2 DHCP"| CLOUD

    R1 -.->|"IPsec IKEv2 VTI"| R2
```

La línea punteada es el túnel entre SEDE1 y SEDE2. El tráfico entre 10.8.25.0/24 y 10.8.26.0/24 viaja por ahí, cifrado con ESP, y el ISP solo ve paquetes entre 200.25.8.2 y 200.25.8.6.

![Topología en PNETLab](imagenes/01-topologia.png)

## Direccionamiento

| Equipo | Interfaz | Dirección IP | Conecta con |
|---|---|---|---|
| SEDE1 | e0/0 | 10.8.25.1/24 | SW1 e0/0 (LAN usuarios, VLAN 10) |
| SEDE1 | e0/1 | 200.25.8.2/30 | ISP e0/0 |
| SEDE1 | Tunnel0 | 172.16.8.1/30 | Tunnel0 de SEDE2 |
| ISP | e0/0 | 200.25.8.1/30 | SEDE1 e0/1 |
| ISP | e0/1 | 200.25.8.5/30 | SEDE2 e0/1 |
| ISP | e0/2 | DHCP de Cloud0 | Internet |
| SEDE2 | e0/0 | 10.8.26.1/24 | SRV eth0 |
| SEDE2 | e0/1 | 200.25.8.6/30 | ISP e0/1 |
| SEDE2 | Tunnel0 | 172.16.8.2/30 | Tunnel0 de SEDE1 |
| SRV | eth0 | 10.8.26.10/24 | SEDE2 e0/0 |
| PC1 | eth0 | DHCP (10.8.25.11/24) | SW1 e0/1 |

## Implementación

### 1. Direccionamiento y conectividad base

Todos los equipos de red llevan la matrícula en el hostname. Ejemplo de SEDE1:

```
hostname SEDE1-20250800
no ip domain-lookup
interface Ethernet0/0
 description LAN usuarios
 ip address 10.8.25.1 255.255.255.0
 no shutdown
interface Ethernet0/1
 description WAN hacia ISP
 ip address 200.25.8.2 255.255.255.252
 no shutdown
```

Interfaces en up/up de SEDE1, ISP y SEDE2, en ese orden:

![Direccionamiento](imagenes/02-direccionamiento.png)

### 2. Base de Internet

**DHCP, NAT y ruta por defecto en SEDE1**

```
ip dhcp excluded-address 10.8.25.1 10.8.25.10
ip dhcp pool USUARIOS
 network 10.8.25.0 255.255.255.0
 default-router 10.8.25.1
 dns-server 8.8.8.8

ip access-list standard NAT-USUARIOS
 permit 10.8.25.0 0.0.0.255

interface Ethernet0/0
 ip nat inside
interface Ethernet0/1
 ip nat outside

ip nat inside source list NAT-USUARIOS interface Ethernet0/1 overload
ip route 0.0.0.0 0.0.0.0 200.25.8.1
```

<details>
<summary>NAT y rutas en SEDE2</summary>

```
ip access-list standard NAT-SERVIDOR
 permit 10.8.26.0 0.0.0.255

interface Ethernet0/0
 ip nat inside
interface Ethernet0/1
 ip nat outside

ip nat inside source list NAT-SERVIDOR interface Ethernet0/1 overload
ip route 0.0.0.0 0.0.0.0 200.25.8.5
ip route 10.8.25.0 255.255.255.0 Tunnel0
```

</details>

**ISP.** Hace NAT hacia Cloud0 solo para sus enlaces públicos y no tiene rutas hacia 10.8.25.0/24 ni 10.8.26.0/24. Su ruta por defecto la recibe por DHCP en e0/2.

```
ip access-list standard NAT-ISP
 permit 200.25.8.0 0.0.0.255

interface Ethernet0/0
 ip nat inside
interface Ethernet0/1
 ip nat inside
interface Ethernet0/2
 ip address dhcp
 ip nat outside

ip nat inside source list NAT-ISP interface Ethernet0/2 overload
```

IP por DHCP y ping a 8.8.8.8 desde PC1:

![DHCP y salida a Internet](imagenes/03-dhcp-internet.png)

Traducciones NAT en SEDE1 (10.8.25.11 hacia 200.25.8.2), en SEDE2 (10.8.26.10 hacia 200.25.8.6) y tabla de rutas del ISP:

![NAT en ambas sedes y rutas del ISP](imagenes/04-nat-isp.png)

**VLAN de usuarios y port-security en SW1**

```
vlan 10
 name USUARIOS

interface Ethernet0/0
 description hacia SEDE1
 switchport mode access
 switchport access vlan 10

interface Ethernet0/1
 description PC1
 switchport mode access
 switchport access vlan 10
 switchport port-security
 switchport port-security maximum 1
 switchport port-security mac-address sticky
 switchport port-security violation restrict
```

![VLAN y port-security](imagenes/05-vlan-portsecurity.png)

### 3. IKEv2 con interfaz virtual

La llave precompartida es `Itla` seguida de los últimos 4 dígitos de la matrícula. Configuración de SEDE1:

```
crypto ikev2 proposal PROP-IKEV2
 encryption aes-cbc-256
 integrity sha256
 group 14

crypto ikev2 policy POL-IKEV2
 proposal PROP-IKEV2

crypto ikev2 keyring KEYRING
 peer SEDE2
  address 200.25.8.6
  pre-shared-key Itla0800

crypto ikev2 profile PERFIL-IKEV2
 match identity remote address 200.25.8.6 255.255.255.255
 identity local address 200.25.8.2
 authentication remote pre-share
 authentication local pre-share
 keyring local KEYRING

crypto ipsec transform-set TS-ESP esp-aes 256 esp-sha256-hmac
 mode tunnel

crypto ipsec profile PERFIL-IPSEC
 set transform-set TS-ESP
 set ikev2-profile PERFIL-IKEV2

interface Tunnel0
 description VPN hacia SEDE2
 ip address 172.16.8.1 255.255.255.252
 ip tcp adjust-mss 1360
 tunnel source Ethernet0/1
 tunnel destination 200.25.8.6
 tunnel mode ipsec ipv4
 tunnel protection ipsec profile PERFIL-IPSEC

ip route 10.8.26.0 255.255.255.0 Tunnel0
```

<details>
<summary>Configuración equivalente en SEDE2</summary>

```
crypto ikev2 proposal PROP-IKEV2
 encryption aes-cbc-256
 integrity sha256
 group 14

crypto ikev2 policy POL-IKEV2
 proposal PROP-IKEV2

crypto ikev2 keyring KEYRING
 peer SEDE1
  address 200.25.8.2
  pre-shared-key Itla0800

crypto ikev2 profile PERFIL-IKEV2
 match identity remote address 200.25.8.2 255.255.255.255
 identity local address 200.25.8.6
 authentication remote pre-share
 authentication local pre-share
 keyring local KEYRING

crypto ipsec transform-set TS-ESP esp-aes 256 esp-sha256-hmac
 mode tunnel

crypto ipsec profile PERFIL-IPSEC
 set transform-set TS-ESP
 set ikev2-profile PERFIL-IKEV2

interface Tunnel0
 description VPN hacia SEDE1
 ip address 172.16.8.2 255.255.255.252
 ip tcp adjust-mss 1360
 tunnel source Ethernet0/1
 tunnel destination 200.25.8.2
 tunnel mode ipsec ipv4
 tunnel protection ipsec profile PERFIL-IPSEC
```

</details>

![Configuración IKEv2](imagenes/06-ikev2-config.png)

Asociación de seguridad IKEv2 entre 200.25.8.2 y 200.25.8.6:

![SA IKEv2](imagenes/07-ikev2-sa.png)

### 4. Dependencia del túnel

SEDE1 llega a 10.8.26.0/24 solo por la ruta estática a través de `Tunnel0`.

| Estado de Tunnel0 | Ruta usada por SEDE1 hacia 10.8.26.0/24 | Resultado |
|---|---|---|
| Activo | Tunnel0 | PC1 llega al servidor; el traceroute pasa por 10.8.25.1 y 172.16.8.2 |
| Apagado | Ruta por defecto hacia el ISP | El ISP no conoce la red privada y el traceroute no llega al servidor |

La primera captura es el traceroute de PC1 con el túnel activo y la segunda es el mismo traceroute con Tunnel0 apagado. Para la prueba se baja y se restaura el túnel en SEDE1:

```
configure terminal
interface Tunnel0
 shutdown
end

configure terminal
interface Tunnel0
 no shutdown
end
```

![Dependencia del túnel](imagenes/08-dependencia-tunel.png)

### 5. Prueba de cifrado

Captura en el enlace SEDE1 e0/1 con ISP e0/0, con el filtro `icmp || esp`:

| Tráfico | Qué se ve en el ISP |
|---|---|
| Ping de PC1 a 8.8.8.8 | ICMP en claro, con origen 200.25.8.2 (traducido por NAT) |
| Ping de PC1 a 10.8.26.10 | Paquetes ESP entre 200.25.8.2 y 200.25.8.6, sin contenido legible |

![Captura en el ISP](imagenes/09-cifrado-wireshark.png)

## Servidor SRV

Ubuntu Server 20.04 con la dirección fija 10.8.26.10/24, OpenSSH y Apache2. El usuario `admin` permite el acceso por SSH. Los paquetes se instalaron con SRV conectado temporalmente a Cloud0, y después se pasó el cable a SEDE2 e0/0.

El cliente SSH de los routers IOL solo ofrece algoritmos antiguos, por eso el servidor habilita `diffie-hellman-group14-sha1` y `ssh-rsa`. Todo lo aplicado al servidor está en [scripts/servidor.sh](scripts/servidor.sh).

Acceso desde SEDE1 con el túnel activo:

```
ssh -l admin 10.8.26.10
copy http://10.8.26.10/index.html null:
```

## Verificación

En los routers y el switch:

```
show ip interface brief
show ip route
show ip nat translations
show ip dhcp binding
show vlan brief
show port-security interface Ethernet0/1
show running-config | section crypto ikev2
show crypto ikev2 sa
show crypto ipsec sa | include encaps|decaps
```

Desde PC1 (VPCS):

```
ip dhcp
ping 8.8.8.8
ping 10.8.26.10
trace 10.8.26.10
```

## Estructura del repositorio

```
.
├── README.md
├── configs/
│   ├── SEDE1.cfg
│   ├── SEDE2.cfg
│   ├── ISP.cfg
│   └── SW1.cfg
├── imagenes/
│   ├── 01-topologia.png
│   ├── 02-direccionamiento.png
│   ├── 03-dhcp-internet.png
│   ├── 04-nat-isp.png
│   ├── 05-vlan-portsecurity.png
│   ├── 06-ikev2-config.png
│   ├── 07-ikev2-sa.png
│   ├── 08-dependencia-tunel.png
│   └── 09-cifrado-wireshark.png
└── scripts/
    └── servidor.sh
```

## Archivos de configuración

| Equipo | Archivo |
|---|---|
| SEDE1-20250800 | [configs/SEDE1.cfg](configs/SEDE1.cfg) |
| SEDE2-20250800 | [configs/SEDE2.cfg](configs/SEDE2.cfg) |
| ISP-20250800 | [configs/ISP.cfg](configs/ISP.cfg) |
| SW1-20250800 | [configs/SW1.cfg](configs/SW1.cfg) |