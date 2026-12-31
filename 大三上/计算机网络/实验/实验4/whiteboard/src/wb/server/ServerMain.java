package wb.server;

import wb.common.Proto;

/** 服务器入口：java -cp whiteboard.jar wb.server.ServerMain [端口] */
public final class ServerMain {
    public static void main(String[] args) throws Exception {
        int port = args.length > 0 ? Integer.parseInt(args[0]) : Proto.DEFAULT_PORT;
        WhiteboardServer server = new WhiteboardServer(port, Proto.DEAD_TIMEOUT_MS);
        server.start();
        Runtime.getRuntime().addShutdownHook(new Thread(() -> WhiteboardServer.log("服务器退出")));
        Thread.currentThread().join();
    }
}
