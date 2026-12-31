/** 页面路由名 */
export class RouteName {
  static readonly GAME: string = 'Game';
  static readonly STATS: string = 'Stats';
  static readonly SETTINGS: string = 'Settings';
}

/** 全局导航栈（Navigation 组件路由） */
export class AppRouter {
  static readonly stack: NavPathStack = new NavPathStack();

  static push(name: string, param?: Object): void {
    AppRouter.stack.pushPathByName(name, param ?? null, true);
  }

  static back(): void {
    AppRouter.stack.pop(true);
  }
}
